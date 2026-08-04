variable "project_id" {
  description = "GCP project ID."
  type        = string
}

variable "gcp_region" {
  description = "GCP region for GKE and Artifact Registry."
  type        = string
  default     = "us-central1"
}

variable "cluster_name" {
  description = "GKE cluster name."
  type        = string
  default     = "datadog-sample-app-gke"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"
}

variable "repository_name" {
  description = "Artifact Registry repository name."
  type        = string
  default     = "datadog-sample-app"
}

variable "subnet_cidr" {
  description = "CIDR block for the GKE subnet."
  type        = string
  default     = "10.10.0.0/20"
}

variable "release_channel" {
  description = "GKE release channel."
  type        = string
  default     = "REGULAR"
}

variable "node_count" {
  description = "Number of GKE nodes in the default node pool."
  type        = number
  default     = 2
}

variable "node_machine_type" {
  description = "GKE node machine type."
  type        = string
  default     = "e2-standard-2"
}

variable "node_disk_size_gb" {
  description = "GKE node disk size in GB."
  type        = number
  default     = 50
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
