variable "cluster_name" {
  description = "Name of the Kubernetes cluster receiving the shared app layer."
  type        = string
}

variable "environment" {
  description = "Environment name used for Datadog tags and app env vars."
  type        = string
  default     = "dev"
}

variable "app_image" {
  description = "Container image for the shared sample app. Leave empty to skip app deployment."
  type        = string
  default     = ""
}

variable "app_replicas" {
  description = "Number of frontend app replicas."
  type        = number
  default     = 1
}

variable "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  type        = string
  default     = "datadog-sample-app"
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
