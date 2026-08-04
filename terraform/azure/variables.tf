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
  description = "Groundcover ingress site passed to the groundcover chart."
  type        = string
  default     = "experiments.platform-dev.grcv.io"
}

variable "app_image" {
  description = "Container image for the sample app. Leave empty to skip app deployment."
  type        = string
  default     = ""
}

variable "app_replicas" {
  description = "Number of frontend app replicas."
  type        = number
  default     = 1
}
