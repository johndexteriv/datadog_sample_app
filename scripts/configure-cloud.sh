#!/usr/bin/env bash
# Interactive local configuration for cloud-specific deploys.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

prompt() {
  local label="$1"
  local default="${2:-}"
  local value

  if [ -n "$default" ]; then
    read -r -p "$label [$default]: " value
    printf '%s' "${value:-$default}"
  else
    read -r -p "$label: " value
    printf '%s' "$value"
  fi
}

prompt_secret() {
  local label="$1"
  local value

  read -r -s -p "$label (leave empty to skip): " value
  echo "" >&2
  printf '%s' "$value"
}

tf_string() {
  local value="${1:-}"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  printf '"%s"' "$value"
}

write_common_tfvars() {
  local file="$REPO_ROOT/terraform/common.tfvars"

  if [ -f "$file" ]; then
    local overwrite
    overwrite="$(prompt "terraform/common.tfvars exists. Overwrite?" "no")"
    if [[ "$overwrite" != "y" && "$overwrite" != "yes" ]]; then
      echo "Keeping existing terraform/common.tfvars"
      return
    fi
  fi

  local environment datadog_api_key datadog_site groundcover_ingestion_key groundcover_site app_replicas
  environment="$(prompt "Environment" "dev")"
  datadog_api_key="$(prompt_secret "Datadog API key")"
  datadog_site="$(prompt "Datadog site" "datadoghq.com")"
  groundcover_ingestion_key="$(prompt_secret "groundcover ingestion key")"
  groundcover_site="$(prompt "groundcover site" "experiments.platform-dev.grcv.io")"
  app_replicas="$(prompt "Frontend app replicas" "1")"

  cat > "$file" <<EOF
environment = $(tf_string "$environment")

datadog_api_key = $(tf_string "$datadog_api_key")
datadog_site    = $(tf_string "$datadog_site")

groundcover_ingestion_key = $(tf_string "$groundcover_ingestion_key")
groundcover_site          = $(tf_string "$groundcover_site")

app_image    = ""
app_replicas = $app_replicas
EOF

  echo "Wrote terraform/common.tfvars"
}

write_aws_tfvars() {
  local file="$REPO_ROOT/terraform/aws/terraform.tfvars"
  local aws_region cluster_name repository_name node_instance_types desired_size min_size max_size

  aws_region="$(prompt "AWS region" "us-east-1")"
  cluster_name="$(prompt "EKS cluster name" "datadog-sample-app-eks")"
  repository_name="$(prompt "ECR repository name" "datadog-sample-app")"
  node_instance_types="$(prompt "EKS node instance types" "[\"t3.large\"]")"
  desired_size="$(prompt "Desired node count" "2")"
  min_size="$(prompt "Minimum node count" "1")"
  max_size="$(prompt "Maximum node count" "4")"

  cat > "$file" <<EOF
aws_region   = $(tf_string "$aws_region")
cluster_name = $(tf_string "$cluster_name")

repository_name     = $(tf_string "$repository_name")
node_instance_types = $node_instance_types
desired_size        = $desired_size
min_size            = $min_size
max_size            = $max_size
EOF

  echo "Wrote terraform/aws/terraform.tfvars"
}

write_gcp_tfvars() {
  local file="$REPO_ROOT/terraform/gcp/terraform.tfvars"
  local project_id gcp_region cluster_name repository_name subnet_cidr release_channel node_count node_machine_type node_disk_size_gb

  project_id="$(prompt "GCP project ID")"
  gcp_region="$(prompt "GCP region" "us-central1")"
  cluster_name="$(prompt "GKE cluster name" "datadog-sample-app-gke")"
  repository_name="$(prompt "Artifact Registry repository name" "datadog-sample-app")"
  subnet_cidr="$(prompt "GKE subnet CIDR" "10.10.0.0/20")"
  release_channel="$(prompt "GKE release channel" "REGULAR")"
  node_count="$(prompt "GKE node count" "2")"
  node_machine_type="$(prompt "GKE node machine type" "e2-standard-2")"
  node_disk_size_gb="$(prompt "GKE node disk size GB" "50")"

  cat > "$file" <<EOF
project_id   = $(tf_string "$project_id")
gcp_region   = $(tf_string "$gcp_region")
cluster_name = $(tf_string "$cluster_name")

repository_name   = $(tf_string "$repository_name")
subnet_cidr       = $(tf_string "$subnet_cidr")
release_channel   = $(tf_string "$release_channel")
node_count        = $node_count
node_machine_type = $(tf_string "$node_machine_type")
node_disk_size_gb = $node_disk_size_gb
EOF

  echo "Wrote terraform/gcp/terraform.tfvars"
}

write_azure_tfvars() {
  local file="$REPO_ROOT/terraform/azure/terraform.tfvars"
  local azure_location resource_group_name cluster_name acr_name acr_sku vnet_cidr aks_subnet_cidr node_count node_vm_size

  azure_location="$(prompt "Azure location" "eastus")"
  resource_group_name="$(prompt "Azure resource group name" "datadog-sample-app-rg")"
  cluster_name="$(prompt "AKS cluster name" "datadog-sample-app-aks")"
  acr_name="$(prompt "ACR name (must be globally unique)" "datadogsampleappacr")"
  acr_sku="$(prompt "ACR SKU" "Basic")"
  vnet_cidr="$(prompt "Azure VNet CIDR" "10.20.0.0/16")"
  aks_subnet_cidr="$(prompt "AKS subnet CIDR" "10.20.1.0/24")"
  node_count="$(prompt "AKS node count" "2")"
  node_vm_size="$(prompt "AKS node VM size" "Standard_D2s_v5")"

  cat > "$file" <<EOF
azure_location      = $(tf_string "$azure_location")
resource_group_name = $(tf_string "$resource_group_name")
cluster_name        = $(tf_string "$cluster_name")
acr_name            = $(tf_string "$acr_name")

acr_sku         = $(tf_string "$acr_sku")
vnet_cidr       = $(tf_string "$vnet_cidr")
aks_subnet_cidr = $(tf_string "$aks_subnet_cidr")
node_count      = $node_count
node_vm_size    = $(tf_string "$node_vm_size")
EOF

  echo "Wrote terraform/azure/terraform.tfvars"
}

echo "Cloud options: aws, gcp, azure"
cloud="$(prompt "Cloud to configure" "aws")"
cloud="$(printf '%s' "$cloud" | tr '[:upper:]' '[:lower:]')"

case "$cloud" in
  aws | gcp | azure) ;;
  *)
    echo "Unsupported cloud: $cloud" >&2
    exit 1
    ;;
esac

write_common_tfvars

case "$cloud" in
  aws) write_aws_tfvars ;;
  gcp) write_gcp_tfvars ;;
  azure) write_azure_tfvars ;;
esac

echo ""
echo "Next step:"
echo "  make deploy-$cloud"
