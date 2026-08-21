output "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  value       = var.app_namespace
}

output "app_service" {
  description = "ClusterIP Service for the app frontend, suitable for port-forward."
  value       = "${var.app_release}-frontend"
}

output "app_load_balancer_service" {
  description = "LoadBalancer Service name for the app frontend, or null when disabled."
  value       = var.app_load_balancer_enabled ? "${var.app_release}-frontend-lb" : null
}

output "app_image" {
  description = "Image the app is running."
  value       = "${var.app_image_repository}:${var.app_image_tag}"
}

output "datadog_agent_enabled" {
  description = "Whether the Datadog Agent was deployed."
  value       = local.deploy_datadog
}

output "groundcover_enabled" {
  description = "Whether the groundcover sensor was deployed."
  value       = local.deploy_groundcover
}

output "dual_shipping_endpoints" {
  description = "Endpoints the Datadog Agent additionally ships to, empty when groundcover is not deployed."
  value = local.deploy_groundcover ? {
    traces  = local.gc_sensor_endpoint
    metrics = local.gc_metrics_endpoint
  } : {}
}
