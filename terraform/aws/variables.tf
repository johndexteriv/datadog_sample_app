variable "aws_region" {
  description = "AWS region for EKS and ECR."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
  default     = "datadog-sample-app-eks"
}

variable "cluster_version" {
  description = "Kubernetes version for EKS."
  type        = string
  default     = "1.33"
}

variable "vpc_cidr" {
  description = "CIDR block for the AWS VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"
}

variable "repository_name" {
  description = "ECR repository name for the sample app image."
  type        = string
  default     = "datadog-sample-app"
}

variable "node_instance_types" {
  description = "EC2 instance types for the EKS node group."
  type        = list(string)
  default     = ["t3.large"]
}

variable "desired_size" {
  description = "Desired number of nodes in the EKS node group."
  type        = number
  default     = 2
}

variable "min_size" {
  description = "Minimum number of nodes in the EKS node group."
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Maximum number of nodes in the EKS node group."
  type        = number
  default     = 4
}

variable "enable_irsa" {
  description = "Enable IAM Roles for Service Accounts."
  type        = bool
  default     = true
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
