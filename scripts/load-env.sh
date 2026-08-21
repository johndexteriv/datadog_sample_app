#!/usr/bin/env bash
# Shared configuration loader. Source this, do not execute it:
#
#   source "$(dirname "$0")/load-env.sh"
#
# Merges deploy/versions.env (pinned versions, committed) with .env (secrets and
# environment, gitignored), applies defaults, derives the in-cluster endpoints, and
# exports TF_VAR_* so Terraform and Helm can never disagree about what to deploy.

# shellcheck disable=SC2148

REPO_ROOT="${REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
export REPO_ROOT

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarn:\033[0m %s\n' "$*" >&2; }
ok()   { printf '\033[1;32m  ok\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# Pinned versions are committed and always required. Read line by line rather than sourced
# so that an already-exported variable wins: that lets CI build and deploy a commit-tagged
# image (IMAGE_TAG=$GITHUB_SHA make demo-up) without editing a committed file. Absent an
# override the pins apply, so ordinary runs stay reproducible.
VERSIONS_FILE="$REPO_ROOT/deploy/versions.env"
[ -f "$VERSIONS_FILE" ] || die "missing $VERSIONS_FILE"
while IFS= read -r _line || [ -n "$_line" ]; do
  case "$_line" in ''|'#'*) continue ;; esac
  _key="${_line%%=*}"
  _val="${_line#*=}"
  if [ -z "${!_key:-}" ]; then
    export "$_key=$_val"
  fi
done < "$VERSIONS_FILE"
unset _line _key _val

# .env is optional so CI can supply everything through the environment instead.
ENV_FILE="${ENV_FILE:-$REPO_ROOT/.env}"
if [ -f "$ENV_FILE" ]; then
  # Refuse to run if the file holding real API keys is tracked. `git add -A` in a repo
  # whose .gitignore was edited is enough to start tracking it, and once it is tracked
  # .gitignore no longer applies, so the next commit publishes the keys.
  if git -C "$REPO_ROOT" ls-files --error-unmatch "$ENV_FILE" >/dev/null 2>&1; then
    printf '\033[1;31merror:\033[0m %s is tracked by git, so your API keys are staged for commit.\n' "$ENV_FILE" >&2
    printf '  untrack it without deleting it, then verify:\n' >&2
    printf '    git rm --cached %s\n' "$(basename "$ENV_FILE")" >&2
    printf '    git check-ignore -v %s\n' "$(basename "$ENV_FILE")" >&2
    exit 1
  fi
  set -a
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  set +a
else
  warn "no $ENV_FILE found; falling back to the current environment"
  warn "create one with: cp .env.example .env"
fi

# Defaults, applied only when unset or empty, so an explicit value always wins.
: "${DD_SITE:=datadoghq.com}"
: "${GC_SITE:=app.groundcover.com}"
: "${CLUSTER_NAME:=datadog-sample-app}"
: "${ENVIRONMENT:=production}"
: "${CLOUD:=aws}"
: "${DD_API_KEY:=}"
: "${DD_APP_KEY:=}"
: "${GC_INGESTION_KEY:=}"
: "${GC_API_KEY:=}"
: "${GC_BACKEND_ID:=}"
: "${GC_API_URL:=https://app.groundcover.com}"
: "${KUBE_CONTEXT:=}"
: "${GCP_PROJECT_ID:=}"

# Whether to assert that data arrived in Datadog. The Agent still ships there either way,
# since it is what forwards to the sensor; this only controls reading the data back. Set
# false when you only care about groundcover, or when the Datadog org that issued the key
# cannot be queried. Reads are reported as skipped, never as passed.
: "${VERIFY_DATADOG:=true}"

# Which components are in play. Empty key means "skip", matching the behavior the
# Terraform roots have always documented.
DEPLOY_DATADOG=false
DEPLOY_GROUNDCOVER=false
[ -n "$DD_API_KEY" ] && DEPLOY_DATADOG=true
[ -n "$GC_INGESTION_KEY" ] && DEPLOY_GROUNDCOVER=true

# The Datadog Agent dual-ships to these. Both target the sensor on 8126; metrics differ
# only by the /datadog path suffix.
# ref: https://docs.groundcover.com/integrations/data-sources/datadog/shipping-from-the-datadog-agent
#
# Derived from the groundcover release name and namespace rather than hardcoded: the chart
# prefixes its Service names with the release name, so a literal "groundcover-sensor"
# silently breaks the moment the release is renamed.
GC_SENSOR_BASE="http://${GROUNDCOVER_RELEASE}-sensor.${GROUNDCOVER_NAMESPACE}.svc.cluster.local:8126"
GC_SENSOR_ENDPOINT="$GC_SENSOR_BASE"
GC_METRICS_ENDPOINT="$GC_SENSOR_BASE/datadog"

# Name of the secret holding the Datadog API key. Created by the installer so the key
# never appears in a values file, a Helm release manifest, or shell history.
DD_SECRET_NAME="${DD_SECRET_NAME:-datadog-api-key}"

export DD_SITE GC_SITE CLUSTER_NAME ENVIRONMENT CLOUD DD_API_KEY DD_APP_KEY \
  GC_INGESTION_KEY GC_API_KEY GC_BACKEND_ID GC_API_URL KUBE_CONTEXT GCP_PROJECT_ID \
  VERIFY_DATADOG \
  DEPLOY_DATADOG DEPLOY_GROUNDCOVER GC_SENSOR_BASE GC_SENSOR_ENDPOINT GC_METRICS_ENDPOINT \
  DD_SECRET_NAME

# Terraform reads the same values through TF_VAR_*, so there is one source of truth and
# no tfvars files to keep in sync.
export TF_VAR_environment="$ENVIRONMENT"
export TF_VAR_cluster_name="$CLUSTER_NAME"
export TF_VAR_datadog_api_key="$DD_API_KEY"
export TF_VAR_datadog_site="$DD_SITE"
export TF_VAR_groundcover_ingestion_key="$GC_INGESTION_KEY"
export TF_VAR_groundcover_site="$GC_SITE"
export TF_VAR_app_image_repository="$IMAGE_REPO"
export TF_VAR_app_image_tag="$IMAGE_TAG"
export TF_VAR_app_chart_version="$APP_CHART_VERSION"
export TF_VAR_datadog_chart_version="$DATADOG_CHART_VERSION"
export TF_VAR_groundcover_chart_version="$GROUNDCOVER_CHART_VERSION"

# Prefer the chart in this checkout so a fresh clone deploys without a published chart.
# Terraform resolves a relative chart path from the root module directory, which is
# terraform/<cloud>/, hence the ../.. prefix.
if [ -d "$REPO_ROOT/charts/datadog-sample-app" ]; then
  export TF_VAR_app_chart="../../charts/datadog-sample-app"
  export TF_VAR_app_chart_is_oci="false"
else
  export TF_VAR_app_chart="$APP_CHART"
  export TF_VAR_app_chart_is_oci="true"
fi
[ -n "$GCP_PROJECT_ID" ] && export TF_VAR_project_id="$GCP_PROJECT_ID"

# require_vars VAR1 VAR2 ... : fail listing every missing variable at once, rather than
# making the user rerun to discover them one at a time.
require_vars() {
  local missing=()
  local var
  for var in "$@"; do
    [ -z "${!var:-}" ] && missing+=("$var")
  done
  if [ ${#missing[@]} -gt 0 ]; then
    printf '\033[1;31merror:\033[0m missing required config: %s\n' "${missing[*]}" >&2
    printf '  set them in %s (copy from .env.example)\n' "$ENV_FILE" >&2
    exit 1
  fi
}

require_tools() {
  local missing=()
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
  done
  if [ ${#missing[@]} -gt 0 ]; then
    die "missing required tools: ${missing[*]}"
  fi
}

# Terraform auto-loads these filenames and they take precedence over TF_VAR_*, so a stray
# one silently overrides everything .env just set. That failure is close to invisible:
# the deploy succeeds, but against a different cluster name than the verifier queries, and
# the mismatch only shows up as "no metrics found" much later. Refuse to run instead.
assert_no_tfvars() {
  local dir="$1"
  local stray=()
  local f
  for f in "$dir"/terraform.tfvars "$dir"/terraform.tfvars.json \
           "$dir"/*.auto.tfvars "$dir"/*.auto.tfvars.json; do
    [ -e "$f" ] && stray+=("$f")
  done
  if [ ${#stray[@]} -gt 0 ]; then
    printf '\033[1;31merror:\033[0m Terraform auto-loads these, and they outrank TF_VAR_* from .env:\n' >&2
    printf '    %s\n' "${stray[@]}" >&2
    printf '  .env is meant to be the only place configuration lives. Move anything you still\n' >&2
    printf '  need into .env and delete the file(s), or pass -var explicitly for a one-off.\n' >&2
    exit 1
  fi
}

# Aborts when the live kubectl context is not the one named in .env. Cheap insurance
# against installing a demo stack into production.
check_kube_context() {
  local current
  current="$(kubectl config current-context 2>/dev/null)" \
    || die "no kubectl context. Point kubectl at a cluster first."
  if [ -n "$KUBE_CONTEXT" ] && [ "$current" != "$KUBE_CONTEXT" ]; then
    die "kubectl context is '$current' but KUBE_CONTEXT is '$KUBE_CONTEXT'. Switch with: kubectl config use-context $KUBE_CONTEXT"
  fi
  kubectl version --request-timeout=10s >/dev/null 2>&1 \
    || die "cannot reach the cluster at context '$current'"
  ok "cluster: $current"
}
