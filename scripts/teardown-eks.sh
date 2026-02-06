#!/usr/bin/env bash
# Tear down all EKS deployment: Kubernetes resources (app, Datadog agent) and
# the EKS cluster, VPC, ECR, and other Terraform-managed resources.
#
# Prerequisites: AWS CLI configured, Terraform >= 1.5
# Usage: ./scripts/teardown-eks.sh
set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

echo "==> Terraform init"
cd terraform
terraform init -input=false

# Configure kubectl so Terraform can delete Kubernetes resources (app, Datadog agent)
CLUSTER_NAME=$(terraform output -raw cluster_name 2>/dev/null || true)
if [ -n "$CLUSTER_NAME" ]; then
  echo "==> Configuring kubectl for EKS (so Terraform can remove K8s resources)"
  CONFIGURE_CMD=$(terraform output -raw configure_kubectl 2>/dev/null || true)
  if [ -n "$CONFIGURE_CMD" ]; then
    $CONFIGURE_CMD || {
      echo "Warning: could not configure kubectl (cluster may already be gone). Continuing with destroy."
    }
  fi
else
  echo "==> No cluster_name output (state may be empty or not applied). Proceeding with destroy."
fi

echo "==> Terraform destroy (EKS, VPC, ECR, Datadog Agent, sample app)"
terraform destroy -auto-approve -input=false

echo ""
echo "=== Teardown complete ==="
echo "EKS cluster, VPC, ECR repository, Datadog Agent, and sample app have been destroyed."
