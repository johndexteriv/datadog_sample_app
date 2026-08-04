output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "registry_url" {
  description = "ECR repository URL for the sample app image."
  value       = local.registry_url
}

output "app_image" {
  description = "Default sample app image URL for this cloud."
  value       = "${local.registry_url}:latest"
}

output "configure_kubeconfig_command" {
  description = "Command to configure kubectl for the EKS cluster."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "ecr_repository_url" {
  description = "Backward-compatible ECR repository URL output."
  value       = local.registry_url
}

output "configure_kubectl" {
  description = "Backward-compatible kubectl configuration command output."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "app_namespace" {
  description = "Kubernetes namespace for the sample app."
  value       = module.kubernetes_app.app_namespace
}

output "app_load_balancer_service" {
  description = "Kubernetes LoadBalancer service name for the app."
  value       = module.kubernetes_app.app_load_balancer_service
}
