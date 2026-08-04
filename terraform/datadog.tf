# Datadog agent namespace
resource "kubernetes_namespace" "datadog" {
  metadata {
    name = "datadog"
  }
}

# Agent secret: dual shipping = Datadog primary (use Datadog API key), Groundcover additional via DD_APM_ADDITIONAL_ENDPOINTS / DD_ADDITIONAL_ENDPOINTS
resource "kubernetes_secret" "datadog" {
  metadata {
    name      = "datadog-secret"
    namespace = kubernetes_namespace.datadog.metadata[0].name
  }
  type = "Opaque"
  data = {
    api-key = var.datadog_api_key
  }
}

# Datadog agent service account
resource "kubernetes_service_account" "datadog" {
  metadata {
    name      = "datadog-agent"
    namespace = kubernetes_namespace.datadog.metadata[0].name
  }
}

# Datadog agent ClusterRole
resource "kubernetes_cluster_role" "datadog" {
  metadata {
    name = "datadog-agent"
  }
  rule {
    api_groups = [""]
    resources  = ["nodes", "nodes/metrics", "nodes/proxy", "services", "events", "endpoints", "pods", "pods/proxy", "pods/metrics", "namespaces", "configmaps"]
    verbs      = ["get", "list", "watch"]
  }
  rule {
    api_groups = ["apps"]
    resources  = ["deployments", "replicasets"]
    verbs      = ["get", "list", "watch"]
  }
  rule {
    api_groups = [""]
    resources  = ["nodes/stats"]
    verbs      = ["create"]
  }
}

# Datadog agent ClusterRoleBinding
resource "kubernetes_cluster_role_binding" "datadog" {
  metadata {
    name = "datadog-agent"
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role.datadog.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.datadog.metadata[0].name
    namespace = kubernetes_namespace.datadog.metadata[0].name
  }
}

# Datadog agent DaemonSet
resource "kubernetes_daemonset" "datadog" {
  metadata {
    name      = "datadog-agent"
    namespace = kubernetes_namespace.datadog.metadata[0].name
  }
  spec {
    selector {
      match_labels = {
        app = "datadog-agent"
      }
    }
    template {
      metadata {
        labels = {
          app = "datadog-agent"
        }
      }
      spec {
        service_account_name = kubernetes_service_account.datadog.metadata[0].name
        container {
          name              = "datadog-agent"
          image             = "gcr.io/datadoghq/agent:7"
          image_pull_policy = "Always"
          port {
            container_port = 8126
            host_port      = 8126
            name           = "traceport"
            protocol       = "TCP"
          }
          port {
            container_port = 8125
            host_port      = 8125
            name           = "dogstatsdport"
            protocol       = "UDP"
          }
          env {
            name = "DD_API_KEY"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.datadog.metadata[0].name
                key  = "api-key"
              }
            }
          }
          env {
            name  = "DD_SITE"
            value = "datadoghq.com"
          }
          # Additional = Groundcover (per Groundcover docs: use "groundcover-nokeyneeded")
          env {
            name  = "DD_APM_ADDITIONAL_ENDPOINTS"
            value = "{\"http://groundcover-sensor.groundcover.svc.cluster.local:8126\": [\"groundcover-nokeyneeded\"]}"
          }
          env {
            name  = "DD_ADDITIONAL_ENDPOINTS"
            value = "{\"http://groundcover-custom-metrics.groundcover.svc.cluster.local:8429/datadog\": [\"groundcover-nokeyneeded\"]}"
          }
          env {
            name  = "KUBERNETES"
            value = "true"
          }
          env {
            name  = "DD_LOGS_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_LOGS_CONFIG_CONTAINER_COLLECT_ALL"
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
          env {
            name  = "DD_PROCESS_AGENT_ENABLED"
            value = "true"
          }
          env {
            name  = "DD_ORCHESTRATOR_EXPLORER_ENABLED"
            value = "true"
          }
          env {
            name = "DD_KUBERNETES_KUBELET_HOST"
            value_from {
              field_ref {
                field_path = "status.hostIP"
              }
            }
          }
          env {
            name = "DD_HOSTNAME"
            value_from {
              field_ref {
                field_path = "spec.nodeName"
              }
            }
          }
          volume_mount {
            name       = "dockersocket"
            mount_path = "/var/run/docker.sock"
          }
          volume_mount {
            name       = "procdir"
            mount_path = "/host/proc"
            read_only  = true
          }
          volume_mount {
            name       = "cgroups"
            mount_path = "/host/sys/fs/cgroup"
            read_only  = true
          }
          resources {
            requests = {
              memory = "256Mi"
              cpu    = "200m"
            }
            limits = {
              memory = "512Mi"
              cpu    = "500m"
            }
          }
        }
        volume {
          name = "dockersocket"
          host_path {
            path = "/var/run/docker.sock"
          }
        }
        volume {
          name = "procdir"
          host_path {
            path = "/proc"
          }
        }
        volume {
          name = "cgroups"
          host_path {
            path = "/sys/fs/cgroup"
          }
        }
      }
    }
  }
}
