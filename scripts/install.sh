#!/usr/bin/env bash
# Install the whole stack into an existing Kubernetes cluster: groundcover sensor, then
# Datadog Agent, then the sample app. Idempotent; safe to re-run to upgrade.
#
#   ./scripts/install.sh                 # everything, using .env
#   ./scripts/install.sh --local         # kind/minikube profile (no LoadBalancer)
#   ./scripts/install.sh --app-only      # redeploy just the app
#   ./scripts/install.sh --skip-groundcover
#   ./scripts/install.sh --no-test       # skip the in-cluster chain assertion
#
# Ordering matters and is deliberate. The Datadog Agent dual-ships to the groundcover
# sensor, and an Agent started before the sensor Service exists reports a 403
# "API Key invalid" that looks like a Datadog credentials problem but is not.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/load-env.sh
source "$REPO_ROOT/scripts/load-env.sh"

LOCAL_PROFILE=false
APP_ONLY=false
SKIP_DATADOG=false
SKIP_GROUNDCOVER=false
RUN_TEST=true
CHART_OVERRIDE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --local)             LOCAL_PROFILE=true ;;
    --app-only)          APP_ONLY=true ;;
    --skip-datadog)      SKIP_DATADOG=true ;;
    --skip-groundcover)  SKIP_GROUNDCOVER=true ;;
    --no-test)           RUN_TEST=false ;;
    --chart)             CHART_OVERRIDE="${2:-}"; shift ;;
    -h|--help)           sed -n '2,16p' "$0"; exit 0 ;;
    *)                   die "unknown flag: $1 (try --help)" ;;
  esac
  shift
done

$SKIP_DATADOG && DEPLOY_DATADOG=false
$SKIP_GROUNDCOVER && DEPLOY_GROUNDCOVER=false
if $APP_ONLY; then
  DEPLOY_DATADOG=false
  DEPLOY_GROUNDCOVER=false
fi

# ---------------------------------------------------------------------------
# Preflight. Every check that can fail the install runs before anything is changed,
# so a misconfiguration costs seconds instead of a half-applied stack.
# ---------------------------------------------------------------------------

log "Preflight"
require_tools helm kubectl

helm_version="$(helm version --template '{{.Version}}' 2>/dev/null | sed 's/^v//')"
helm_major="${helm_version%%.*}"
helm_rest="${helm_version#*.}"
helm_minor="${helm_rest%%.*}"
if [ "${helm_major:-0}" -lt 3 ] || { [ "${helm_major:-0}" -eq 3 ] && [ "${helm_minor:-0}" -lt 8 ]; }; then
  die "helm $helm_version is too old; OCI chart support needs >= 3.8"
fi
ok "helm $helm_version"

check_kube_context

if ! $APP_ONLY && ! $DEPLOY_DATADOG && ! $DEPLOY_GROUNDCOVER; then
  warn "both DD_API_KEY and GC_INGESTION_KEY are empty: deploying the app with no agents."
  warn "It will serve traffic but report no telemetry anywhere."
fi

if $DEPLOY_GROUNDCOVER && [ -n "$GC_INGESTION_KEY" ]; then
  # This key installs the sensor (global.groundcover_token), so it has to be a Sensor type
  # ingestion key. Catching an API key pasted here is the point: both are copied from the
  # same settings area, and the failure otherwise appears much later as the sensor failing
  # to reach the backend.
  case "$GC_INGESTION_KEY" in
    gcik_*) ok "groundcover ingestion key looks well formed" ;;
    *) warn "GC_INGESTION_KEY does not start with 'gcik_', so it may not be an ingestion key. The sensor needs a Sensor type ingestion key (Settings -> Access -> Ingestion Keys), not an API key." ;;
  esac
fi

# Resolve where the app chart comes from. Prefer the copy in this repo when present, so
# a fresh clone works before any chart has been published; fall back to the OCI registry
# for the no-clone path. Both are the same pinned version.
LOCAL_CHART="$REPO_ROOT/charts/datadog-sample-app"
if [ -n "$CHART_OVERRIDE" ]; then
  APP_CHART_SOURCE="$CHART_OVERRIDE"
  APP_CHART_ARGS=()
elif [ -d "$LOCAL_CHART" ]; then
  APP_CHART_SOURCE="$LOCAL_CHART"
  APP_CHART_ARGS=()
else
  APP_CHART_SOURCE="$APP_CHART"
  APP_CHART_ARGS=(--version "$APP_CHART_VERSION")
fi
ok "app chart: $APP_CHART_SOURCE"

VALUES_DIR="$REPO_ROOT/deploy/values"
OVERLAY_DIR="$(mktemp -d)"
trap 'rm -rf "$OVERLAY_DIR"' EXIT

# ---------------------------------------------------------------------------
# 1. groundcover sensor
# ---------------------------------------------------------------------------

if $DEPLOY_GROUNDCOVER; then
  require_vars GC_INGESTION_KEY GC_SITE CLUSTER_NAME
  log "Installing groundcover sensor ($GROUNDCOVER_CHART_VERSION) into $GROUNDCOVER_NAMESPACE"

  helm repo add groundcover "$GROUNDCOVER_CHART_REPO" --force-update >/dev/null
  helm repo update groundcover >/dev/null

  # Secrets go in a generated overlay rather than on the command line, so they stay out
  # of shell history and process listings.
  cat > "$OVERLAY_DIR/groundcover.yaml" <<EOF
global:
  groundcover_token: "$GC_INGESTION_KEY"
  ingress:
    site: "$GC_SITE"
clusterId: "$CLUSTER_NAME"
EOF

  helm upgrade --install "$GROUNDCOVER_RELEASE" "$GROUNDCOVER_CHART" \
    --version "$GROUNDCOVER_CHART_VERSION" \
    --namespace "$GROUNDCOVER_NAMESPACE" --create-namespace \
    -f "$VALUES_DIR/groundcover.yaml" \
    -f "$OVERLAY_DIR/groundcover.yaml" \
    --timeout 10m

  # The Agent needs this Service to exist before it starts, or its first dual-ship
  # attempts fail in a way that is easy to misread as a Datadog auth problem.
  log "Waiting for the sensor Service to be created"
  for i in $(seq 1 60); do
    if kubectl get svc "${GROUNDCOVER_RELEASE}-sensor" -n "$GROUNDCOVER_NAMESPACE" >/dev/null 2>&1; then
      ok "${GROUNDCOVER_RELEASE}-sensor exists"
      break
    fi
    [ "$i" -eq 60 ] && die "sensor Service never appeared. Check: kubectl get pods -n $GROUNDCOVER_NAMESPACE"
    sleep 5
  done
else
  log "Skipping groundcover (no GC_INGESTION_KEY, or --skip-groundcover)"
fi

# ---------------------------------------------------------------------------
# 2. Datadog Agent
# ---------------------------------------------------------------------------

if $DEPLOY_DATADOG; then
  require_vars DD_API_KEY DD_SITE CLUSTER_NAME
  log "Installing Datadog Agent ($DATADOG_CHART_VERSION) into $DATADOG_NAMESPACE"

  helm repo add datadog "$DATADOG_CHART_REPO" --force-update >/dev/null
  helm repo update datadog >/dev/null

  kubectl create namespace "$DATADOG_NAMESPACE" --dry-run=client -o yaml | kubectl apply -f - >/dev/null

  # The API key lives only in this Secret, never in a values file or a Helm release
  # manifest (which is readable by anyone who can read Secrets in that namespace anyway,
  # but `helm get values` would otherwise expose it far more widely).
  kubectl create secret generic "$DD_SECRET_NAME" \
    --namespace "$DATADOG_NAMESPACE" \
    --from-literal=api-key="$DD_API_KEY" \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  ok "secret $DD_SECRET_NAME"

  # Dual-shipping endpoints are written as a values file, never with --set: helm's --set
  # parses a leading '{' as a list literal and would rewrite
  #   {"http://host:8126": ["key"]}  ->  ["http://host:8126": ["key"]]
  # which the Agent silently fails to parse.
  {
    printf 'datadog:\n'
    printf '  apiKeyExistingSecret: "%s"\n' "$DD_SECRET_NAME"
    printf '  site: "%s"\n' "$DD_SITE"
    printf '  clusterName: "%s"\n' "$CLUSTER_NAME"
    printf '  tags:\n'
    printf '    - "env:%s"\n' "$ENVIRONMENT"
    if $DEPLOY_GROUNDCOVER; then
      printf '  envDict:\n'
      printf '    DD_APM_ADDITIONAL_ENDPOINTS: %s\n' "'{\"$GC_SENSOR_ENDPOINT\": [\"groundcover-nokeyneeded\"]}'"
      printf '    DD_ADDITIONAL_ENDPOINTS: %s\n' "'{\"$GC_METRICS_ENDPOINT\": [\"groundcover-nokeyneeded\"]}'"
    fi
  } > "$OVERLAY_DIR/datadog.yaml"

  if $DEPLOY_GROUNDCOVER; then
    ok "dual shipping traces -> $GC_SENSOR_ENDPOINT"
    ok "dual shipping metrics -> $GC_METRICS_ENDPOINT"
  else
    warn "groundcover not deployed, so the Agent ships to Datadog only"
  fi

  helm upgrade --install "$DATADOG_RELEASE" "$DATADOG_CHART" \
    --version "$DATADOG_CHART_VERSION" \
    --namespace "$DATADOG_NAMESPACE" \
    -f "$VALUES_DIR/datadog.yaml" \
    -f "$OVERLAY_DIR/datadog.yaml" \
    --timeout 10m
else
  log "Skipping Datadog Agent (no DD_API_KEY, or --skip-datadog)"
fi

# ---------------------------------------------------------------------------
# 3. Sample app
# ---------------------------------------------------------------------------

log "Installing sample app ($IMAGE_REPO:$IMAGE_TAG) into $APP_NAMESPACE"

app_args=(
  --namespace "$APP_NAMESPACE" --create-namespace
  --set "image.repository=$IMAGE_REPO"
  --set "image.tag=$IMAGE_TAG"
  --set "datadog.env=$ENVIRONMENT"
  --wait --timeout 5m
)

# kind and minikube have no LoadBalancer controller, so the Service would hang in
# <pending> forever and --wait would time out.
if $LOCAL_PROFILE; then
  app_args+=(--set service.loadBalancer.enabled=false)
  ok "local profile: LoadBalancer disabled, use port-forward"
fi

helm upgrade --install "$APP_RELEASE" "$APP_CHART_SOURCE" \
  "${APP_CHART_ARGS[@]+"${APP_CHART_ARGS[@]}"}" \
  "${app_args[@]}"

# ---------------------------------------------------------------------------
# 4. Verify the chain in-cluster
# ---------------------------------------------------------------------------

if $RUN_TEST; then
  log "Verifying the service chain end to end"
  if helm test "$APP_RELEASE" --namespace "$APP_NAMESPACE" --timeout 5m; then
    ok "chain verified"
  else
    kubectl logs -n "$APP_NAMESPACE" -l "app.kubernetes.io/instance=$APP_RELEASE" \
      --tail=30 --all-containers 2>/dev/null || true
    die "chain verification failed. Inspect: kubectl get pods -n $APP_NAMESPACE"
  fi
fi

echo ""
log "Install complete"
printf '  cluster name in both backends: %s\n' "$CLUSTER_NAME"
printf '  app:         kubectl get pods -n %s\n' "$APP_NAMESPACE"
$DEPLOY_DATADOG && printf '  datadog:     kubectl get pods -n %s\n' "$DATADOG_NAMESPACE"
$DEPLOY_GROUNDCOVER && printf '  groundcover: kubectl get pods -n %s\n' "$GROUNDCOVER_NAMESPACE"
echo ""
if $LOCAL_PROFILE; then
  printf '  open the UI:  kubectl port-forward -n %s svc/%s-frontend 8080:80\n' "$APP_NAMESPACE" "$APP_RELEASE"
else
  printf '  open the UI:  kubectl get svc -n %s %s-frontend-lb\n' "$APP_NAMESPACE" "$APP_RELEASE"
fi
printf '  prove it works end to end (queries both backends):  make e2e\n'
