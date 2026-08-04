output "cluster_name" {
  description = "GKE cluster name."
  value       = google_container_cluster.app.name
}

output "registry_url" {
  description = "Artifact Registry image URL without a tag."
  value       = local.registry_url
}

output "app_image" {
  description = "Default sample app image URL for this cloud."
  value       = "${local.registry_url}:latest"
}

output "configure_kubeconfig_command" {
  description = "Command to configure kubectl for the GKE cluster."
  value       = "gcloud container clusters get-credentials ${google_container_cluster.app.name} --region ${var.gcp_region} --project ${var.project_id}"
}

output "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  value       = module.kubernetes_app.app_namespace
}

output "app_load_balancer_service" {
  description = "Kubernetes LoadBalancer service name for the app."
  value       = module.kubernetes_app.app_load_balancer_service
}
