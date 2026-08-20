#!/usr/bin/env bash
# Finish AWS app deploy when EKS/ECR already exist: build image, push to ECR,
# then apply the shared Kubernetes layer with app_image.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$REPO_ROOT/terraform/aws"
source "$REPO_ROOT/scripts/terraform-common-vars.sh"
load_terraform_common_vars

REGISTRY_URL=$(terraform -chdir="$TF_DIR" output -raw registry_url)
REGION=$(echo "${REGISTRY_URL%%/*}" | cut -d. -f4)
cd "$REPO_ROOT"

echo "==> Docker login to ECR"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "${REGISTRY_URL%%/*}"

echo "==> Build Go binary for linux/amd64"
# -w only, never -s: groundcover's eBPF sensor attaches uprobes to Go's statically
# linked crypto/tls and needs the symbol table. -s drops it entirely (verified: 0 of 3
# crypto/tls.(*Conn).Write symbols survive), silently disabling TLS capture so the
# outbound GenAI calls go unseen. -w drops only DWARF, which uprobes do not need.
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-w" -o server .

echo "==> Build and push app image (linux/amd64 for EKS)"
docker build --platform linux/amd64 -t "$REGISTRY_URL:latest" "$REPO_ROOT"
docker push "$REGISTRY_URL:latest"
rm -f server

echo "==> Terraform apply (deploy shared Kubernetes app)"
terraform -chdir="$TF_DIR" apply -auto-approve -input=false "${terraform_common_args[@]+"${terraform_common_args[@]}"}" -var="app_image=$REGISTRY_URL:latest"

echo ""
echo "=== App deploy complete ==="
echo "Get app URL (LoadBalancer):"
echo "  kubectl get svc -n datadog-sample-app datadog-sample-app-lb"
echo "Or port-forward:"
echo "  kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80"
echo "  Then open http://localhost:8080"
