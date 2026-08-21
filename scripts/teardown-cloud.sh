#!/usr/bin/env bash
# Destroy everything Terraform created for one cloud: the cluster, its network, and the
# three Helm releases inside it.
#
#   ./scripts/teardown-cloud.sh          # uses CLOUD from .env
#   ./scripts/teardown-cloud.sh gcp
#
# Do not delete Terraform state first. State is the only record of what exists; without
# it these resources have to be hunted down by hand in the cloud console.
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

require_tools terraform

# Deliberately a warning, not the hard failure the deploy path uses. A stray tfvars can
# misdirect a destroy, but refusing to run would leave a cluster and a NAT gateway billing,
# which is far worse than proceeding with a caveat.
for _tfvars in "$TF_DIR"/terraform.tfvars "$TF_DIR"/terraform.tfvars.json \
               "$TF_DIR"/*.auto.tfvars "$TF_DIR"/*.auto.tfvars.json; do
  [ -e "$_tfvars" ] && warn "$_tfvars overrides TF_VAR_* from .env; if this destroy targets the wrong resources, that is why"
done
unset _tfvars

log "Terraform init ($CLOUD)"
terraform -chdir="$TF_DIR" init -input=false

# The Helm releases live inside the cluster, so the provider needs working credentials to
# delete them before the cluster itself goes away. If the cluster is already gone this
# fails harmlessly and the destroy proceeds.
if kubeconfig_cmd="$(terraform -chdir="$TF_DIR" output -raw configure_kubeconfig_command 2>/dev/null)"; then
  log "Configuring kubectl so in-cluster resources can be removed"
  eval "$kubeconfig_cmd" || warn "could not configure kubectl; the cluster may already be gone"
else
  warn "no cluster in state; proceeding straight to destroy"
fi

log "Terraform destroy ($CLOUD)"
terraform -chdir="$TF_DIR" destroy -auto-approve -input=false

echo ""
log "Teardown complete"
