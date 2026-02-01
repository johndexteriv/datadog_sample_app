#!/usr/bin/env bash
# Push app image to ECR and roll out to EKS.
# Requires: AWS CLI, Docker, kubectl context set to EKS, Terraform ECR already applied.
set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

echo "==> Getting ECR URL from Terraform"
cd terraform
terraform init -input=false -backend=true 2>/dev/null || true
ECR_URL=$(terraform output -raw ecr_repository_url 2>/dev/null) || {
  echo "Error: could not get ecr_repository_url. Run 'cd terraform && terraform apply' first."
  exit 1
}
cd "$REPO_ROOT"

REGISTRY="${ECR_URL%%/*}"
# ECR URL is like 123456789012.dkr.ecr.us-east-1.amazonaws.com/datadog-sample-app
REGION=$(echo "$REGISTRY" | cut -d. -f4)

echo "==> Docker login to ECR"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY"

echo "==> Build app image (linux/amd64 for EKS)"
docker build --platform linux/amd64 -t "$ECR_URL:latest" "$REPO_ROOT"

echo "==> Push to ECR"
docker push "$ECR_URL:latest"

echo "==> Ensure namespace and deployment exist"
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml

echo "==> Set deployment image and roll out"
kubectl set image deployment/datadog-sample-app datadog-sample-app="$ECR_URL:latest" -n datadog-sample-app
kubectl set image deployment/datadog-sample-app datadog-sample-app="$ECR_URL:latest" -n datadog-sample-app --record 2>/dev/null || true
kubectl rollout status deployment/datadog-sample-app -n datadog-sample-app --timeout=300s

echo ""
echo "=== Push and rollout complete ==="
echo "App image: $ECR_URL:latest"
echo "Port-forward: kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80"
echo "Then open http://localhost:8080"
