output "cluster_name" {
  description = "AKS cluster name."
  value       = azurerm_kubernetes_cluster.app.name
}

output "registry_url" {
  description = "ACR image URL without a tag."
  value       = local.registry_url
}

output "app_image" {
  description = "Default sample app image URL for this cloud."
  value       = "${local.registry_url}:latest"
}

output "configure_kubeconfig_command" {
  description = "Command to configure kubectl for the AKS cluster."
  value       = "az aks get-credentials --resource-group ${azurerm_resource_group.app.name} --name ${azurerm_kubernetes_cluster.app.name}"
}

output "registry_name" {
  description = "Azure Container Registry resource name."
  value       = azurerm_container_registry.app.name
}

output "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  value       = module.kubernetes_app.app_namespace
}

output "app_load_balancer_service" {
  description = "Kubernetes LoadBalancer service name for the app."
  value       = module.kubernetes_app.app_load_balancer_service
}
