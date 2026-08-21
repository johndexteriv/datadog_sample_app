#!/usr/bin/env bash
# Full cloud lifecycle in one command: provision a cluster, deploy the app, the Datadog
# Agent and the groundcover sensor, prove telemetry reached both backends, then destroy
# everything.
#
#   ./scripts/e2e-cloud.sh                     # CLOUD from .env, published chart
#   ./scripts/e2e-cloud.sh --cloud gcp
#   ./scripts/e2e-cloud.sh --keep              # leave the cluster up for debugging
#   ./scripts/e2e-cloud.sh --local-chart       # test the working copy instead of the release
#   ./scripts/e2e-cloud.sh --no-datadog-verify # only prove groundcover received the data
#
# Teardown runs from an EXIT trap rather than as a final step, so a failure anywhere still
# destroys the cluster. Leaving an EKS control plane and a NAT gateway running because a
# test failed is the expensive mistake this guards against.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/load-env.sh
source "$REPO_ROOT/scripts/load-env.sh"

KEEP=false
USE_LOCAL_CHART=false
E2E_CLOUD="$CLOUD"

while [ $# -gt 0 ]; do
  case "$1" in
    --cloud)              E2E_CLOUD="${2:?--cloud needs a value}"; shift ;;
    --keep)               KEEP=true ;;
    --local-chart)        USE_LOCAL_CHART=true ;;
    --no-datadog-verify)  VERIFY_DATADOG=false ;;
    -h|--help)            sed -n '2,16p' "$0"; exit 0 ;;
    *)                    die "unknown flag: $1 (try --help)" ;;
  esac
  shift
done
export VERIFY_DATADOG

case "$E2E_CLOUD" in
  aws|gcp|azure) ;;
  *) die "unsupported cloud '$E2E_CLOUD' (expected aws, gcp, or azure)" ;;
esac

PHASE_NAMES=()
PHASE_RESULTS=()
record() { PHASE_NAMES+=("$1"); PHASE_RESULTS+=("$2"); }
phase()  { echo ""; printf '\033[1;36m=== %s\033[0m\n' "$*"; }

START_TS="$(date +%s)"

# ---------------------------------------------------------------------------
# Preflight. Everything that can fail cheaply runs before anything is provisioned, so a
# missing credential costs seconds instead of twenty minutes and a cluster.
# ---------------------------------------------------------------------------

phase "Preflight"
require_tools terraform kubectl helm jq curl
case "$E2E_CLOUD" in
  aws)   require_tools aws ;;
  gcp)   require_tools gcloud; require_vars GCP_PROJECT_ID ;;
  azure) require_tools az ;;
esac

# DD_API_KEY is always required even when Datadog is not being verified: the Agent is what
# forwards to the sensor, so without it there is no dual shipping to observe. DD_APP_KEY is
# only ever used to read Datadog back, so it is required exactly when that is being checked.
require_vars DD_API_KEY GC_INGESTION_KEY GC_API_KEY CLUSTER_NAME
if [ "$VERIFY_DATADOG" = true ]; then
  require_vars DD_APP_KEY
else
  warn "Datadog readback disabled: the Agent still ships and still dual-ships, but this run will not prove data arrived in Datadog"
fi

# The sensor installs with this as global.groundcover_token, so it must be a Sensor type
# ingestion key rather than an API key.
case "$GC_INGESTION_KEY" in
  gcik_*) ok "groundcover ingestion key is well formed" ;;
  *) warn "GC_INGESTION_KEY does not start with 'gcik_'; the sensor needs a Sensor type ingestion key, not an API key" ;;
esac

case "$E2E_CLOUD" in
  aws)
    aws sts get-caller-identity >/dev/null 2>&1 \
      || die "AWS credentials are expired or missing. Refresh them (e.g. saml2aws login) and re-run."
    ok "aws: $(aws sts get-caller-identity --query Account --output text 2>/dev/null)"
    ;;
esac

# Exercise the published artifacts by default, so this validates what a new user actually
# gets rather than the working copy.
if $USE_LOCAL_CHART; then
  ok "chart: local working copy"
else
  export TF_VAR_app_chart="$APP_CHART"
  export TF_VAR_app_chart_is_oci="true"
  export TF_VAR_app_chart_version="$APP_CHART_VERSION"
  ok "chart: $APP_CHART version $APP_CHART_VERSION"

  # Fail now if the release was never published, rather than after the cluster exists.
  chart_ref="${APP_CHART#oci://}"
  helm show chart "oci://$chart_ref" --version "$APP_CHART_VERSION" >/dev/null 2>&1 \
    || die "cannot pull $APP_CHART version $APP_CHART_VERSION. Publish the release first, or pass --local-chart."
  ok "published chart is reachable"
fi
ok "cloud: $E2E_CLOUD, cluster: $CLUSTER_NAME"
record "preflight" pass

# ---------------------------------------------------------------------------
# Teardown trap. Armed only now: before this point nothing exists, and running a destroy
# against empty state would just be noise.
# ---------------------------------------------------------------------------

cleanup() {
  local rc=$?
  trap - EXIT
  if $KEEP; then
    echo ""
    warn "--keep set: the cluster is still running and still costing money"
    warn "destroy it with: make down CLOUD=$E2E_CLOUD"
    exit "$rc"
  fi
  phase "Teardown (always runs)"
  if bash "$REPO_ROOT/scripts/teardown-cloud.sh" "$E2E_CLOUD"; then
    record "teardown" pass
  else
    record "teardown" fail
    warn "TEARDOWN FAILED. Resources may still be billing."
    warn "retry with: make down CLOUD=$E2E_CLOUD"
    rc=1
  fi
  summarize
  exit "$rc"
}

summarize() {
  local elapsed=$(($(date +%s) - START_TS))
  local i failed=0
  echo ""
  printf '\033[1m=== Summary (%dm %ds) ===\033[0m\n' "$((elapsed / 60))" "$((elapsed % 60))"
  for i in "${!PHASE_NAMES[@]}"; do
    if [ "${PHASE_RESULTS[$i]}" = pass ]; then
      printf '  \033[1;32mPASS\033[0m %s\n' "${PHASE_NAMES[$i]}"
    else
      printf '  \033[1;31mFAIL\033[0m %s\n' "${PHASE_NAMES[$i]}"
      failed=1
    fi
  done
  [ "$failed" -eq 0 ] && printf '\n\033[1;32mEnd-to-end verified in %s.\033[0m\n' "$E2E_CLOUD"
}

trap cleanup EXIT

# ---------------------------------------------------------------------------
# Deploy
# ---------------------------------------------------------------------------

phase "Provisioning $E2E_CLOUD and deploying the stack"
if bash "$REPO_ROOT/scripts/deploy-cloud.sh" "$E2E_CLOUD"; then
  record "deploy infra, app, Agent, and sensor" pass
else
  record "deploy infra, app, Agent, and sensor" fail
  die "deploy failed; tearing down"
fi

# ---------------------------------------------------------------------------
# The service chain
# ---------------------------------------------------------------------------

phase "Verifying the six-service chain"
if helm test "$APP_RELEASE" -n "$APP_NAMESPACE" --timeout 6m; then
  record "chain reaches all six hops" pass
else
  record "chain reaches all six hops" fail
  kubectl logs -n "$APP_NAMESPACE" "job/${APP_RELEASE}-test-checkout" --tail=30 2>/dev/null || true
  die "the chain is broken; tearing down"
fi

# ---------------------------------------------------------------------------
# Dual shipping, as configuration
# ---------------------------------------------------------------------------

# Distinct from "data arrived": this asserts the Agent is actually pointed at the sensor.
# If the endpoints are wrong, groundcover stays empty while Datadog looks perfect, and the
# cause is a config typo rather than anything to do with the app.
phase "Confirming the Agent is configured to dual ship"
agent_env="$(kubectl get daemonset -n "$DATADOG_NAMESPACE" \
  -l app.kubernetes.io/component=agent -o json 2>/dev/null \
  | jq -r '.items[0].spec.template.spec.containers[]?.env[]?
           | select(.name | test("ADDITIONAL_ENDPOINTS"))
           | "\(.name)=\(.value)"' 2>/dev/null)"

if [ -z "$agent_env" ]; then
  record "Agent dual-ship endpoints configured" fail
  warn "no *_ADDITIONAL_ENDPOINTS on the Agent DaemonSet; dual shipping is not configured"
else
  echo "$agent_env" | sed 's/^/    /'
  dual_ok=true
  echo "$agent_env" | grep -q "DD_APM_ADDITIONAL_ENDPOINTS=.*$GC_SENSOR_ENDPOINT" \
    || { warn "traces are not pointed at $GC_SENSOR_ENDPOINT"; dual_ok=false; }
  echo "$agent_env" | grep -q "DD_ADDITIONAL_ENDPOINTS=.*$GC_METRICS_ENDPOINT" \
    || { warn "metrics are not pointed at $GC_METRICS_ENDPOINT"; dual_ok=false; }

  # An in-cluster sensor does not authenticate the Agent, so groundcover documents this
  # placeholder as required verbatim. Substituting a real ingestion key here is a tempting
  # and plausible-looking mistake, so assert the placeholder survived.
  if ! echo "$agent_env" | grep -q 'groundcover-nokeyneeded'; then
    warn "the dual-ship endpoints do not carry the literal 'groundcover-nokeyneeded' placeholder"
    dual_ok=false
  fi

  if $dual_ok; then
    ok "traces  -> $GC_SENSOR_ENDPOINT"
    ok "metrics -> $GC_METRICS_ENDPOINT"
    ok "placeholder key intact (no real credential on this path)"
    record "Agent dual-ship endpoints configured" pass
  else
    record "Agent dual-ship endpoints configured" fail
  fi
fi

# ---------------------------------------------------------------------------
# Sensor plumbing
# ---------------------------------------------------------------------------

phase "Checking sensor health and Agent connectivity"
if bash "$REPO_ROOT/scripts/verify-groundcover.sh"; then
  record "sensor reachable from the Agent" pass
else
  record "sensor reachable from the Agent" fail
fi

# ---------------------------------------------------------------------------
# The backends
# ---------------------------------------------------------------------------

phase "Querying Datadog and groundcover for the telemetry"
if bash "$REPO_ROOT/scripts/e2e-verify.sh"; then
  record "telemetry present in both backends" pass
else
  record "telemetry present in both backends" fail
fi

# Any failed phase must make the whole run fail, but teardown still has to happen, so the
# exit code is handed to the trap rather than returned directly.
for r in "${PHASE_RESULTS[@]}"; do
  [ "$r" = pass ] || exit 1
done
exit 0
