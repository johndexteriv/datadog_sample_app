variable "aws_region" {
  description = "AWS region for EKS and supporting resources"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
  default     = "dexter-sample-java-app-eks"
}

variable "cluster_version" {
  description = "Kubernetes version for EKS (use a currently supported version, e.g. 1.31+)"
  type        = string
  default     = "1.31"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "environment" {
  description = "Environment name (e.g. dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "node_instance_types" {
  description = "EC2 instance types for EKS node group (t3.large = 8GB RAM so app + agent + system pods fit)"
  type        = list(string)
  default     = ["t3.large"]
}

variable "desired_size" {
  description = "Desired number of nodes in the EKS node group"
  type        = number
  default     = 2
}

variable "min_size" {
  description = "Minimum number of nodes"
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Maximum number of nodes"
  type        = number
  default     = 4
}

variable "datadog_api_key" {
  description = "Datadog API key (used when not single-shipping to Groundcover)"
  type        = string
  sensitive   = true
  default     = "ca403a6a3ef41a59fe88ecc4fff08529"
}

# Groundcover single shipping (BYOC): agent sends traces/metrics to Groundcover only
variable "groundcover_byoc_endpoint" {
  description = "Groundcover BYOC endpoint for single shipping (e.g. https://experiments.platform-dev.grcv.io)"
  type        = string
  default     = "https://experiments.platform-dev.grcv.io"
}

variable "groundcover_ingestion_key" {
  description = "Groundcover ingestion key for single shipping (use TF_VAR_groundcover_ingestion_key)"
  type        = string
  sensitive   = true
  default     = "gcik_AEBAAAHR_3OPTE25Z_IVXICBBE_7Q36ZG3N"
}

variable "app_image" {
  description = "Container image for the sample app (e.g. <account>.dkr.ecr.<region>.amazonaws.com/datadog-sample-app:latest)"
  type        = string
  default     = ""
}

variable "app_replicas" {
  description = "Number of sample app replicas (default 1 to fit small node groups; increase when nodes have more memory)"
  type        = number
  default     = 1
}

variable "enable_irsa" {
  description = "Enable IAM Roles for Service Accounts"
  type        = bool
  default     = true
}
