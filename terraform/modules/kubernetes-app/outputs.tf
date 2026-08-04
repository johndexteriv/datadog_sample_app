output "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  value       = var.app_namespace
}

output "app_load_balancer_service" {
  description = "Kubernetes LoadBalancer service name for the sample app."
  value       = local.deploy_app ? "datadog-sample-app-lb" : null
}

output "datadog_agent_enabled" {
  description = "Whether the Datadog Agent resources are enabled."
  value       = local.deploy_datadog
}

output "groundcover_enabled" {
  description = "Whether the groundcover Helm release is enabled."
  value       = var.groundcover_ingestion_key != ""
}
