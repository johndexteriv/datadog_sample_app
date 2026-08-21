variable "azure_location" {
  description = "Azure region for AKS and ACR."
  type        = string
  default     = "eastus"
}

variable "resource_group_name" {
  description = "Azure resource group name."
  type        = string
  default     = "datadog-sample-app-rg"
}

variable "cluster_name" {
  description = "AKS cluster name."
  type        = string
  default     = "datadog-sample-app-aks"
}

variable "kubernetes_version" {
  description = "AKS Kubernetes version. Leave null to use Azure's default."
  type        = string
  default     = null
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"
}

variable "acr_name" {
  description = "Globally unique Azure Container Registry name."
  type        = string
  default     = "datadogsampleappacr"
}

variable "acr_sku" {
  description = "Azure Container Registry SKU."
  type        = string
  default     = "Basic"
}

variable "vnet_cidr" {
  description = "CIDR block for the Azure VNet."
  type        = string
  default     = "10.20.0.0/16"
}

variable "aks_subnet_cidr" {
  description = "CIDR block for the AKS subnet."
  type        = string
  default     = "10.20.1.0/24"
}

variable "node_count" {
  description = "Number of AKS nodes."
  type        = number
  default     = 2
}

variable "node_vm_size" {
  description = "AKS node VM size."
  type        = string
  default     = "Standard_D2s_v5"
}

variable "datadog_api_key" {
  description = "Datadog API key. Leave empty to skip the Datadog Agent."
  type        = string
  sensitive   = true
  default     = ""
}

variable "datadog_site" {
  description = "Datadog site for the Agent."
  type        = string
  default     = "datadoghq.com"
}

variable "groundcover_ingestion_key" {
  description = "Groundcover ingestion key. Leave empty to skip the groundcover Helm release."
  type        = string
  sensitive   = true
  default     = ""
}

variable "groundcover_site" {
  description = "groundcover ingestion site. app.groundcover.com for SaaS, or your BYOC endpoint."
  type        = string
  default     = "app.groundcover.com"
}

variable "app_replicas" {
  description = "Number of frontend replicas. Other services in the chain stay at one."
  type        = number
  default     = 2
}

# ---------------------------------------------------------------------------
# Shared app and chart settings. Identical across all cloud roots; the defaults come
# from deploy/versions.env, which scripts/load-env.sh also exports as TF_VAR_*.
# ---------------------------------------------------------------------------

variable "app_image_repository" {
  description = "App image repository. Public, so no build, push, or registry credentials are needed."
  type        = string
  default     = "ghcr.io/johndexteriv/datadog-sample-app"
}

variable "app_image_tag" {
  description = "App image tag."
  type        = string
  default     = "1.0.0"
}

variable "app_chart" {
  description = "App chart location: a path inside this repo, or oci://ghcr.io/johndexteriv/charts/datadog-sample-app."
  type        = string
  default     = "../../charts/datadog-sample-app"
}

variable "app_chart_is_oci" {
  description = "Set true when app_chart is remote, so app_chart_version is applied."
  type        = bool
  default     = false
}

variable "app_chart_version" {
  description = "App chart version, used only when app_chart_is_oci is true."
  type        = string
  default     = "1.0.0"
}

variable "datadog_chart_version" {
  description = "Pinned Datadog chart version."
  type        = string
  default     = "3.240.0"
}

variable "groundcover_chart_version" {
  description = "Pinned groundcover chart version."
  type        = string
  default     = "1.12.269"
}

variable "create_registry" {
  description = "Create a private container registry. Off by default: the app image is public, so a per-cloud registry is only useful for mirroring it privately."
  type        = bool
  default     = false
}
