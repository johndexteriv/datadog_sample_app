#!/usr/bin/env bash
# Finish EKS app deploy: build image, push to ECR, terraform apply with app_image.
# Run this when the cluster already exists but the app/LoadBalancer were not created
# (e.g. deploy-all.sh was interrupted after the first terraform apply).
set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

cd terraform
ECR_URL=$(terraform output -raw ecr_repository_url)
REGION=$(echo "${ECR_URL%%/*}" | cut -d. -f4)
cd "$REPO_ROOT"

echo "==> Docker login to ECR"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "${ECR_URL%%/*}"

echo "==> Build Go binary for linux/amd64"
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o server .

echo "==> Build and push app image (linux/amd64 for EKS)"
docker build --platform linux/amd64 -t "$ECR_URL:latest" "$REPO_ROOT"
docker push "$ECR_URL:latest"
rm -f server

echo "==> Terraform apply (deploy app)"
cd "$REPO_ROOT/terraform"
terraform apply -auto-approve -input=false -var="app_image=$ECR_URL:latest"

echo ""
echo "=== App deploy complete ==="
echo "Get app URL (LoadBalancer):"
echo "  kubectl get svc -n datadog-sample-app datadog-sample-app-lb"
echo "Or port-forward:"
echo "  kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80"
echo "  Then open http://localhost:8080"
