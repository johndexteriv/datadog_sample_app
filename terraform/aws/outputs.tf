output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "configure_kubeconfig_command" {
  description = "Command to point kubectl at this cluster."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  value       = module.kubernetes_app.app_namespace
}

output "app_service" {
  description = "ClusterIP Service for the frontend, suitable for port-forward."
  value       = module.kubernetes_app.app_service
}

output "app_load_balancer_service" {
  description = "LoadBalancer Service name for the frontend."
  value       = module.kubernetes_app.app_load_balancer_service
}

output "app_image" {
  description = "Image the app is running."
  value       = module.kubernetes_app.app_image
}

output "datadog_agent_enabled" {
  description = "Whether the Datadog Agent was deployed."
  value       = module.kubernetes_app.datadog_agent_enabled
}

output "groundcover_enabled" {
  description = "Whether the groundcover sensor was deployed."
  value       = module.kubernetes_app.groundcover_enabled
}

output "dual_shipping_endpoints" {
  description = "Endpoints the Datadog Agent additionally ships to."
  value       = module.kubernetes_app.dual_shipping_endpoints
}

output "registry_url" {
  description = "Private ECR repository URL, null unless create_registry is true."
  value       = local.registry_url
}
