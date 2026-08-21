variable "cluster_name" {
  description = "Cluster identity as it appears in both backends: groundcover clusterId and Datadog clusterName."
  type        = string
}

variable "environment" {
  description = "Environment name used for DD_ENV and the Datadog env tag."
  type        = string
  default     = "production"
}

# ---------------------------------------------------------------------------
# Sample app
# ---------------------------------------------------------------------------

variable "app_chart" {
  description = "App chart location. Defaults to the copy in this repo so a fresh clone works with no published chart; set to oci://ghcr.io/johndexteriv/charts/datadog-sample-app to pull the released one."
  type        = string
  default     = "../../charts/datadog-sample-app"
}

variable "app_chart_is_oci" {
  description = "Whether app_chart is a remote (OCI or repo) chart, in which case app_chart_version is applied. A local path has no version to resolve."
  type        = bool
  default     = false
}

variable "app_chart_version" {
  description = "App chart version, used only when app_chart_is_oci is true."
  type        = string
  default     = "1.0.0"
}

variable "app_image_repository" {
  description = "App image repository. Public by default, so no registry credentials or image build are needed."
  type        = string
  default     = "ghcr.io/johndexteriv/datadog-sample-app"
}

variable "app_image_tag" {
  description = "App image tag. Must match the chart appVersion unless deliberately pinning."
  type        = string
  default     = "1.0.0"
}

variable "app_release" {
  description = "Helm release name for the sample app."
  type        = string
  default     = "datadog-sample-app"
}

variable "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  type        = string
  default     = "datadog-sample-app"
}

variable "app_replicas" {
  description = "Number of frontend replicas. Other services in the chain stay at one."
  type        = number
  default     = 2
}

variable "app_load_balancer_enabled" {
  description = "Create a LoadBalancer Service for the frontend. Disable on clusters with no LoadBalancer controller, where the Service would hang pending forever."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Datadog
# ---------------------------------------------------------------------------

variable "datadog_api_key" {
  description = "Datadog API key. Leave empty to skip the Datadog Agent entirely."
  type        = string
  sensitive   = true
  default     = ""
}

variable "datadog_site" {
  description = "Datadog site, e.g. datadoghq.com, datadoghq.eu, us5.datadoghq.com."
  type        = string
  default     = "datadoghq.com"
}

variable "datadog_chart_repository" {
  description = "Helm repository hosting the official Datadog chart."
  type        = string
  default     = "https://helm.datadoghq.com"
}

variable "datadog_chart_version" {
  description = "Pinned Datadog chart version. Keep in step with deploy/versions.env."
  type        = string
  default     = "3.240.0"
}

variable "datadog_release" {
  description = "Helm release name for the Datadog Agent."
  type        = string
  default     = "datadog"
}

variable "datadog_namespace" {
  description = "Namespace for the Datadog Agent."
  type        = string
  default     = "datadog"
}

variable "datadog_secret_name" {
  description = "Name of the Secret holding the Datadog API key under the key 'api-key'."
  type        = string
  default     = "datadog-api-key"
}

# ---------------------------------------------------------------------------
# groundcover
# ---------------------------------------------------------------------------

variable "groundcover_ingestion_key" {
  description = "groundcover ingestion key, passed to the sensor as global.groundcover_token. Must be a Sensor type ingestion key. Leave empty to skip groundcover entirely."
  type        = string
  sensitive   = true
  default     = ""
}

variable "groundcover_site" {
  description = "groundcover ingestion site. app.groundcover.com for SaaS, or your BYOC endpoint."
  type        = string
  default     = "app.groundcover.com"
}

variable "groundcover_chart_repository" {
  description = "Helm repository hosting the groundcover chart."
  type        = string
  default     = "https://helm.groundcover.com"
}

variable "groundcover_chart_version" {
  description = "Pinned groundcover chart version. Keep in step with deploy/versions.env."
  type        = string
  default     = "1.12.269"
}

variable "groundcover_release" {
  description = "Helm release name for groundcover. The sensor and custom-metrics Service names, and therefore the Agent's dual-ship endpoints, are derived from this."
  type        = string
  default     = "groundcover"
}

variable "groundcover_namespace" {
  description = "Namespace for the groundcover sensor."
  type        = string
  default     = "groundcover"
}
