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
