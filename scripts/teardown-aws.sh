#!/usr/bin/env bash
# Tear down all AWS infrastructure and assets managed by Terraform:
#   - EKS cluster and node group
#   - VPC, subnets, NAT gateway
#   - ECR repository
#   - Kubernetes resources (Datadog Agent, sample app namespaces/deployments/services)
#
# Prerequisites: AWS CLI configured with credentials that can delete these resources
# Usage: ./scripts/teardown-aws.sh
set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

echo "==> Terraform init"
cd terraform
terraform init -input=false

# Configure kubectl so Terraform can delete Kubernetes resources (Datadog Agent, sample app)
CLUSTER_NAME=$(terraform output -raw cluster_name 2>/dev/null || true)
if [ -n "$CLUSTER_NAME" ]; then
  echo "==> Configuring kubectl for EKS (so Terraform can remove in-cluster resources)"
  CONFIGURE_CMD=$(terraform output -raw configure_kubectl 2>/dev/null || true)
  if [ -n "$CONFIGURE_CMD" ]; then
    $CONFIGURE_CMD || {
      echo "Warning: could not configure kubectl (cluster may already be gone). Continuing with destroy."
    }
  fi
else
  echo "==> No cluster in state (nothing applied yet or state empty). Proceeding with destroy."
fi

echo "==> Terraform destroy (EKS, VPC, ECR, Datadog Agent, sample app)"
terraform destroy -auto-approve -input=false

echo ""
echo "=== Teardown complete ==="
echo "All AWS infrastructure and assets have been destroyed:"
echo "  - EKS cluster and node group"
echo "  - VPC, subnets, NAT gateway"
echo "  - ECR repository"
echo "  - Kubernetes resources (Datadog Agent, sample app)"
