#!/usr/bin/env bash
# Finish GCP app deploy when GKE and Artifact Registry already exist.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$REPO_ROOT/terraform/gcp"
source "$REPO_ROOT/scripts/terraform-common-vars.sh"
load_terraform_common_vars

REGISTRY_URL=$(terraform -chdir="$TF_DIR" output -raw registry_url)
REGISTRY_HOST="${REGISTRY_URL%%/*}"

echo "==> Docker login to Artifact Registry"
gcloud auth configure-docker "$REGISTRY_HOST" --quiet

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
echo "=== GCP app deploy complete ==="
echo "Get app URL:"
echo "  kubectl get svc -n datadog-sample-app datadog-sample-app-lb"
