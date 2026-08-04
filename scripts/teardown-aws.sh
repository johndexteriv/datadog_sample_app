#!/usr/bin/env bash
# Tear down all AWS infrastructure and assets managed by Terraform:
#   - EKS cluster and node group
#   - VPC, subnets, NAT gateway
#   - ECR repository
#   - Kubernetes resources (Datadog Agent, sample app namespaces/deployments/services)
#
# Prerequisites: AWS CLI configured with credentials that can delete these resources
# Usage: ./scripts/teardown-aws.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$REPO_ROOT/terraform/aws"
LEGACY_STATE="$REPO_ROOT/terraform/terraform.tfstate"
source "$REPO_ROOT/scripts/terraform-common-vars.sh"
load_terraform_common_vars

state_args=()
current_state_resources="$(terraform -chdir="$TF_DIR" state list 2>/dev/null || true)"
legacy_state_resources=""
if [ -f "$LEGACY_STATE" ]; then
  legacy_state_resources="$(terraform -chdir="$TF_DIR" state list -state="$LEGACY_STATE" 2>/dev/null || true)"
fi

if [ -z "$current_state_resources" ] && [ -n "$legacy_state_resources" ]; then
  echo "==> Using legacy Terraform state at terraform/terraform.tfstate"
  state_args=("-state=$LEGACY_STATE")
fi

echo "==> Terraform init (AWS)"
terraform -chdir="$TF_DIR" init -input=false

# Configure kubectl so Terraform can delete Kubernetes resources (Datadog Agent, sample app)
if CLUSTER_NAME=$(terraform -chdir="$TF_DIR" output "${state_args[@]+"${state_args[@]}"}" -raw cluster_name 2>/dev/null) && is_terraform_output_value "$CLUSTER_NAME"; then
  echo "==> Configuring kubectl for EKS (so Terraform can remove in-cluster resources)"
  if CONFIGURE_CMD=$(terraform -chdir="$TF_DIR" output "${state_args[@]+"${state_args[@]}"}" -raw configure_kubeconfig_command 2>/dev/null) && is_terraform_output_value "$CONFIGURE_CMD"; then
    $CONFIGURE_CMD || {
      echo "Warning: could not configure kubectl (cluster may already be gone). Continuing with destroy."
    }
  elif CONFIGURE_CMD=$(terraform -chdir="$TF_DIR" output "${state_args[@]+"${state_args[@]}"}" -raw configure_kubectl 2>/dev/null) && is_terraform_output_value "$CONFIGURE_CMD"; then
    $CONFIGURE_CMD || {
      echo "Warning: could not configure kubectl (cluster may already be gone). Continuing with destroy."
    }
  else
    echo "Warning: could not read kubeconfig command from Terraform output. Continuing with destroy."
  fi
else
  echo "==> No cluster in state (nothing applied yet or state empty). Proceeding with destroy."
fi

echo "==> Terraform destroy (EKS, VPC, ECR, shared Kubernetes resources)"
terraform -chdir="$TF_DIR" destroy -auto-approve -input=false "${state_args[@]+"${state_args[@]}"}" "${terraform_common_args[@]+"${terraform_common_args[@]}"}"

echo ""
echo "=== Teardown complete ==="
echo "All AWS infrastructure and assets have been destroyed:"
echo "  - EKS cluster and node group"
echo "  - VPC, subnets, NAT gateway"
echo "  - ECR repository"
echo "  - Shared Kubernetes resources (Datadog Agent, groundcover, sample app)"
