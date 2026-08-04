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

locals {
  downstream_services = {
    catalog = {
      name           = "datadog-sample-catalog"
      role           = "catalog"
      dd_service     = "datadog-sample-catalog"
      downstream_url = "http://datadog-sample-inventory.datadog-sample-app.svc.cluster.local"
    }
    inventory = {
      name           = "datadog-sample-inventory"
      role           = "inventory"
      dd_service     = "datadog-sample-inventory"
      downstream_url = "http://datadog-sample-payment.datadog-sample-app.svc.cluster.local"
    }
    payment = {
      name           = "datadog-sample-payment"
      role           = "payment"
      dd_service     = "datadog-sample-payment"
      downstream_url = "http://datadog-sample-shipping.datadog-sample-app.svc.cluster.local"
    }
    shipping = {
      name           = "datadog-sample-shipping"
      role           = "shipping"
      dd_service     = "datadog-sample-shipping"
      downstream_url = ""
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
        annotations = {
          "ad.datadoghq.com/datadog-sample-app.logs" = "[{\"source\":\"go\",\"service\":\"datadog-sample-frontend\"}]"
        }
      }

      spec {
        container {
          name              = "datadog-sample-app"
          image             = var.app_image
          image_pull_policy = "Always"

          port {
            container_port = 8080
            name           = "http"
          }

          # Datadog tracing and DogStatsD export to the Datadog Agent on the same node.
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
            name  = "DD_SERVICE"
            value = "datadog-sample-frontend"
          }
          env {
            name  = "APP_ROLE"
            value = "frontend"
          }
          env {
            name  = "DOWNSTREAM_URL"
            value = "http://datadog-sample-catalog.datadog-sample-app.svc.cluster.local"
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
            name  = "DD_TRACE_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_LOGS_INJECTION"
            value = "true"
          }
          env {
            name  = "DD_PROFILING_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_RUNTIME_METRICS_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_TRACE_SAMPLE_RATE"
            value = "1.0"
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

resource "kubernetes_deployment" "microservice" {
  for_each = var.app_image != "" ? local.downstream_services : {}

  wait_for_rollout = false

  metadata {
    name      = each.value.name
    namespace = kubernetes_namespace.app.metadata[0].name
    labels = {
      app     = each.value.name
      role    = each.value.role
      version = "v1"
    }
  }

  spec {
    replicas = 1

    selector {
      match_labels = {
        app = each.value.name
      }
    }

    template {
      metadata {
        labels = {
          app     = each.value.name
          role    = each.value.role
          version = "v1"
        }
        annotations = {
          "ad.datadoghq.com/datadog-sample-app.logs" = "[{\"source\":\"go\",\"service\":\"${each.value.dd_service}\"}]"
        }
      }

      spec {
        container {
          name              = "datadog-sample-app"
          image             = var.app_image
          image_pull_policy = "Always"

          port {
            container_port = 8080
            name           = "http"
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
            name  = "DD_SERVICE"
            value = each.value.dd_service
          }
          env {
            name  = "APP_ROLE"
            value = each.value.role
          }
          env {
            name  = "DOWNSTREAM_URL"
            value = each.value.downstream_url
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
            name  = "DD_TRACE_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_LOGS_INJECTION"
            value = "true"
          }
          env {
            name  = "DD_PROFILING_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_RUNTIME_METRICS_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_TRACE_SAMPLE_RATE"
            value = "1.0"
          }

          resources {
            requests = {
              memory = "128Mi"
              cpu    = "50m"
            }
            limits = {
              memory = "256Mi"
              cpu    = "200m"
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

resource "kubernetes_service" "microservice" {
  for_each = var.app_image != "" ? local.downstream_services : {}

  metadata {
    name      = each.value.name
    namespace = kubernetes_namespace.app.metadata[0].name
    labels = {
      app  = each.value.name
      role = each.value.role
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
      app = each.value.name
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
