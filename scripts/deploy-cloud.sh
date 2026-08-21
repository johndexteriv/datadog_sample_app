#!/usr/bin/env bash
# Provision a cloud cluster and deploy the whole stack onto it, in one Terraform apply.
#
#   ./scripts/deploy-cloud.sh            # uses CLOUD from .env
#   ./scripts/deploy-cloud.sh gcp
#
# This replaces the previous per-cloud deploy plus deploy-app-only scripts. Those existed
# because the app image had to be built and pushed to a per-cloud registry between two
# Terraform applies. The image is public now, so there is nothing to build and one apply
# is enough.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/load-env.sh
source "$REPO_ROOT/scripts/load-env.sh"

CLOUD="${1:-$CLOUD}"
case "$CLOUD" in
  aws|gcp|azure) ;;
  *) die "unsupported cloud '$CLOUD' (expected aws, gcp, or azure)" ;;
esac

TF_DIR="$REPO_ROOT/terraform/$CLOUD"
[ -d "$TF_DIR" ] || die "missing $TF_DIR"

log "Preflight"
require_tools terraform kubectl helm
assert_no_tfvars "$TF_DIR"

case "$CLOUD" in
  aws)   require_tools aws ;;
  gcp)   require_tools gcloud; require_vars GCP_PROJECT_ID ;;
  azure) require_tools az ;;
esac

if [ -z "$DD_API_KEY" ] && [ -z "$GC_INGESTION_KEY" ]; then
  warn "both DD_API_KEY and GC_INGESTION_KEY are empty: the app will deploy with no agents"
fi
ok "cloud: $CLOUD, cluster: $CLUSTER_NAME"

log "Terraform init ($CLOUD)"
terraform -chdir="$TF_DIR" init -input=false

# Single apply: cluster, then the groundcover, Datadog, and app Helm releases. All
# configuration arrives through the TF_VAR_* variables exported by load-env.sh, so there
# are no tfvars files to keep in sync.
log "Terraform apply ($CLOUD): cluster plus groundcover, Datadog, and the app"
terraform -chdir="$TF_DIR" apply -auto-approve -input=false

log "Configuring kubectl"
kubeconfig_cmd="$(terraform -chdir="$TF_DIR" output -raw configure_kubeconfig_command)"
eval "$kubeconfig_cmd"
ok "$kubeconfig_cmd"

# Terraform waited for the release to become ready, but not for the chain to actually
# work end to end. That distinction is the whole point of this repo.
log "Verifying the service chain end to end"
helm test "$APP_RELEASE" --namespace "$APP_NAMESPACE" --timeout 5m

echo ""
log "Deploy complete"
terraform -chdir="$TF_DIR" output
echo ""
printf '  prove telemetry reached both backends:  make e2e\n'
printf '  tear everything down:                   make down CLOUD=%s\n' "$CLOUD"
