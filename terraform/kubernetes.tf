# Kubernetes provider configured from EKS module outputs (no data source lookup,
# so the cluster does not need to exist at plan time)
provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name]
  }
}

# Application namespace
resource "kubernetes_namespace" "app" {
  metadata {
    name = "datadog-sample-app"
    labels = {
      name = "datadog-sample-app"
    }
  }
}

# Sample app deployment (wait_for_rollout = false so apply does not block if pods are slow or failing)
resource "kubernetes_deployment" "app" {
  count = var.app_image != "" ? 1 : 0

  wait_for_rollout = false

  metadata {
    name      = "datadog-sample-app"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels = {
      app     = "datadog-sample-app"
      version = "v1"
    }
  }

  spec {
    replicas = var.app_replicas

    selector {
      match_labels = {
        app = "datadog-sample-app"
      }
    }

    template {
      metadata {
        labels = {
          app     = "datadog-sample-app"
          version = "v1"
        }
      }

      spec {
        container {
          name  = "datadog-sample-app"
          image = var.app_image
          image_pull_policy = "Always"

          port {
            container_port = 8080
            name          = "http"
          }

          env {
            name = "DD_AGENT_HOST"
            value_from {
              field_ref {
                field_path = "status.hostIP"
              }
            }
          }
          env {
            name  = "DD_TRACE_AGENT_PORT"
            value = "8126"
          }
          env {
            name  = "DD_DOGSTATSD_PORT"
            value = "8125"
          }
          env {
            name = "DD_ENTITY_ID"
            value_from {
              field_ref {
                field_path = "metadata.uid"
              }
            }
          }
          env {
            name  = "DD_ENV"
            value = var.environment
          }
          env {
            name  = "DD_VERSION"
            value = "1.0.0"
          }
          env {
            name  = "DD_SERVICE"
            value = "datadog-sample-app"
          }
          env {
            name  = "DD_LOGS_INJECTION"
            value = "true"
          }
          env {
            name  = "DD_TRACE_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_APM_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_APM_NON_LOCAL_TRAFFIC"
            value = "true"
          }

          resources {
            requests = {
              memory = "192Mi"
              cpu    = "100m"
            }
            limits = {
              memory = "448Mi"
              cpu    = "300m"
            }
          }

          liveness_probe {
            http_get {
              path = "/api/health/live"
              port = 8080
            }
            initial_delay_seconds = 15
            period_seconds        = 10
          }

          readiness_probe {
            http_get {
              path = "/api/health/ready"
              port = 8080
            }
            initial_delay_seconds = 5
            period_seconds        = 5
          }
        }
      }
    }
  }
}

# Sample app service
resource "kubernetes_service" "app" {
  count = var.app_image != "" ? 1 : 0

  metadata {
    name      = "datadog-sample-app"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels = {
      app = "datadog-sample-app"
    }
  }

  spec {
    type = "ClusterIP"
    port {
      port        = 80
      target_port = 8080
      protocol    = "TCP"
      name        = "http"
    }
    selector = {
      app = "datadog-sample-app"
    }
  }
}

# Optional: LoadBalancer service for external UI access
resource "kubernetes_service" "app_lb" {
  count = var.app_image != "" ? 1 : 0

  metadata {
    name      = "datadog-sample-app-lb"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels = {
      app = "datadog-sample-app"
    }
  }

  spec {
    type = "LoadBalancer"
    port {
      port        = 80
      target_port = 8080
      protocol    = "TCP"
      name        = "http"
    }
    selector = {
      app = "datadog-sample-app"
    }
  }
}
