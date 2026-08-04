#!/usr/bin/env bash
# Tear down GCP infrastructure and shared Kubernetes resources managed by Terraform.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$REPO_ROOT/terraform/gcp"
source "$REPO_ROOT/scripts/terraform-common-vars.sh"
load_terraform_common_vars

echo "==> Terraform init (GCP)"
terraform -chdir="$TF_DIR" init -input=false

if CONFIGURE_CMD=$(terraform -chdir="$TF_DIR" output -raw configure_kubeconfig_command 2>/dev/null) && is_terraform_output_value "$CONFIGURE_CMD"; then
  echo "==> Configuring kubectl for GKE (so Terraform can remove in-cluster resources)"
  $CONFIGURE_CMD || {
    echo "Warning: could not configure kubectl (cluster may already be gone). Continuing with destroy."
  }
else
  echo "==> No kubeconfig command output. Proceeding with destroy."
fi

echo "==> Terraform destroy (GKE, VPC, Artifact Registry, shared Kubernetes resources)"
terraform -chdir="$TF_DIR" destroy -auto-approve -input=false "${terraform_common_args[@]+"${terraform_common_args[@]}"}"

echo ""
echo "=== GCP teardown complete ==="
