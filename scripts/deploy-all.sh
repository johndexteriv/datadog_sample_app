#!/usr/bin/env bash
# Deploy EKS cluster and sample app in one flow:
# 1. Terraform apply (EKS, ECR, Datadog Agent; no app)
# 2. Build and push app image to ECR
# 3. Terraform apply again to deploy the app
set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

echo "==> Terraform init"
cd terraform
terraform init -input=false

echo "==> Terraform apply (EKS, ECR, Datadog Agent)"
terraform apply -auto-approve -input=false -var="app_image="

ECR_URL=$(terraform output -raw ecr_repository_url)
REGISTRY="${ECR_URL%%/*}"
# ECR URL is like 123456789012.dkr.ecr.us-east-1.amazonaws.com/datadog-sample-app
REGION=$(echo "$REGISTRY" | cut -d. -f4)
CLUSTER_NAME=$(terraform output -raw cluster_name)

echo "==> Docker login to ECR"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY"

echo "==> Build Go binary for linux/amd64 (on host; avoids Go SIGSEGV under Docker/QEMU on ARM)"
cd "$REPO_ROOT"
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o server .
echo "==> Build and push app image (linux/amd64 for EKS)"
docker build --platform linux/amd64 -t "$ECR_URL:latest" "$REPO_ROOT"
docker push "$ECR_URL:latest"
rm -f server

echo "==> Terraform apply (deploy app)"
cd "$REPO_ROOT/terraform"
terraform apply -auto-approve -input=false -var="app_image=$ECR_URL:latest"

echo ""
echo "=== Deploy complete ==="
echo "Configure kubectl:"
echo "  aws eks update-kubeconfig --region $REGION --name $CLUSTER_NAME"
echo ""
echo "Get app URL (LoadBalancer):"
echo "  kubectl get svc -n datadog-sample-app datadog-sample-app-lb"
echo ""
echo "Or port-forward:"
echo "  kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80"
echo "  Then open http://localhost:8080"
