output "cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS cluster API endpoint"
  value       = module.eks.cluster_endpoint
  sensitive   = true
}

output "cluster_certificate_authority_data" {
  description = "Base64-encoded CA certificate for the cluster"
  value       = module.eks.cluster_certificate_authority_data
  sensitive   = true
}

output "configure_kubectl" {
  description = "Command to configure kubectl for the EKS cluster"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "ecr_repository_url" {
  description = "ECR repository URL for the sample app image"
  value       = aws_ecr_repository.app.repository_url
}

output "app_namespace" {
  description = "Kubernetes namespace for the sample app"
  value       = kubernetes_namespace.app.metadata[0].name
}

output "app_load_balancer_service" {
  description = "Kubernetes LoadBalancer service name for the app; get hostname with: kubectl get svc -n datadog-sample-app datadog-sample-app-lb"
  value       = var.app_image != "" ? "datadog-sample-app-lb" : null
}
