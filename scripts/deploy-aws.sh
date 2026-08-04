#!/usr/bin/env bash
# Deploy AWS infrastructure and the shared Kubernetes app layer:
# 1. Terraform apply for EKS, ECR, and optional observability components
# 2. Build and push the image to ECR
# 3. Terraform apply again with app_image set
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$REPO_ROOT/terraform/aws"
source "$REPO_ROOT/scripts/terraform-common-vars.sh"
load_terraform_common_vars

echo "==> Terraform init (AWS)"
terraform -chdir="$TF_DIR" init -input=false

echo "==> Terraform apply (EKS, ECR, shared Kubernetes prerequisites)"
terraform -chdir="$TF_DIR" apply -auto-approve -input=false "${terraform_common_args[@]+"${terraform_common_args[@]}"}" -var="app_image="

REGISTRY_URL=$(terraform -chdir="$TF_DIR" output -raw registry_url)
REGISTRY_HOST="${REGISTRY_URL%%/*}"
REGION=$(echo "$REGISTRY_HOST" | cut -d. -f4)
CLUSTER_NAME=$(terraform -chdir="$TF_DIR" output -raw cluster_name)

echo "==> Docker login to ECR"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY_HOST"

echo "==> Build Go binary for linux/amd64"
cd "$REPO_ROOT"
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o server .

echo "==> Build and push app image"
docker build --platform linux/amd64 -t "$REGISTRY_URL:latest" "$REPO_ROOT"
docker push "$REGISTRY_URL:latest"
rm -f server

echo "==> Terraform apply (deploy shared Kubernetes app)"
terraform -chdir="$TF_DIR" apply -auto-approve -input=false "${terraform_common_args[@]+"${terraform_common_args[@]}"}" -var="app_image=$REGISTRY_URL:latest"

echo ""
echo "=== AWS deploy complete ==="
echo "Configure kubectl:"
echo "  aws eks update-kubeconfig --region $REGION --name $CLUSTER_NAME"
echo ""
echo "Get app URL:"
echo "  kubectl get svc -n datadog-sample-app datadog-sample-app-lb"
