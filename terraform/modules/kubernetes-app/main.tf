locals {
  deploy_app     = var.app_image != ""
  deploy_datadog = var.datadog_api_key != ""

  # Every value here must carry the same set of keys: Terraform unifies map value types and
  # errors out on heterogeneous objects. Hence genai_* on all entries, not just "ai".
  downstream_services = {
    catalog = {
      name           = "datadog-sample-catalog"
      role           = "catalog"
      dd_service     = "datadog-sample-catalog"
      downstream_url = "http://datadog-sample-inventory.${var.app_namespace}.svc.cluster.local"
      genai_enabled  = "false"
    }
    inventory = {
      name           = "datadog-sample-inventory"
      role           = "inventory"
      dd_service     = "datadog-sample-inventory"
      downstream_url = "http://datadog-sample-payment.${var.app_namespace}.svc.cluster.local"
      genai_enabled  = "false"
    }
    payment = {
      name           = "datadog-sample-payment"
      role           = "payment"
      dd_service     = "datadog-sample-payment"
      downstream_url = "http://datadog-sample-shipping.${var.app_namespace}.svc.cluster.local"
      genai_enabled  = "false"
    }
    shipping = {
      name           = "datadog-sample-shipping"
      role           = "shipping"
      dd_service     = "datadog-sample-shipping"
      downstream_url = "http://datadog-sample-ai.${var.app_namespace}.svc.cluster.local"
      genai_enabled  = "false"
    }
    # Terminal hop. Makes the mock LLM call so groundcover AI Observability has data.
    ai = {
      name           = "datadog-sample-ai"
      role           = "ai"
      dd_service     = "datadog-sample-ai"
      downstream_url = ""
      genai_enabled  = "true"
    }
  }

  # Real provider host is required: groundcover's eBPF GenAI detection is hostname-gated,
  # so a self-hosted mock would only ever register as a plain HTTP span. The key is
  # deliberately bogus, so every call 401s and nothing is ever billed.
  # The gen_ai span itself rides the Datadog Agent's existing dual-ship to the sensor
  # (DD_APM_ADDITIONAL_ENDPOINTS below), so no OTLP endpoint is needed here: the sensor
  # accepts direct OTLP on :4318 with a 200 but silently drops those spans.
  genai_url     = "https://api.openai.com/v1/chat/completions"
  genai_models  = "gpt-4o-mini,gpt-4o,gpt-4-turbo"
  genai_api_key = "sk-fake-not-a-real-key"
}

resource "kubernetes_namespace" "app" {
  metadata {
    name = var.app_namespace
    labels = {
      name = var.app_namespace
    }
  }
}

resource "kubernetes_deployment" "frontend" {
  count            = local.deploy_app ? 1 : 0
  wait_for_rollout = false
  depends_on       = [kubernetes_namespace.app]

  metadata {
    name      = "datadog-sample-app"
    namespace = var.app_namespace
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
            value = "http://datadog-sample-catalog.${var.app_namespace}.svc.cluster.local"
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
  for_each         = local.deploy_app ? local.downstream_services : {}
  wait_for_rollout = false
  depends_on       = [kubernetes_namespace.app]

  metadata {
    name      = each.value.name
    namespace = var.app_namespace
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
            name  = "GENAI_ENABLED"
            value = each.value.genai_enabled
          }
          env {
            name  = "GENAI_URL"
            value = local.genai_url
          }
          env {
            name  = "GENAI_MODEL"
            value = local.genai_models
          }
          # Intentionally an invalid key: the call must reach the real OpenAI host to be
          # classified as gen_ai, but must never actually succeed or cost anything.
          env {
            name  = "GENAI_API_KEY"
            value = local.genai_api_key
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
  for_each   = local.deploy_app ? local.downstream_services : {}
  depends_on = [kubernetes_namespace.app]

  metadata {
    name      = each.value.name
    namespace = var.app_namespace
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

resource "kubernetes_service" "frontend" {
  count      = local.deploy_app ? 1 : 0
  depends_on = [kubernetes_namespace.app]

  metadata {
    name      = "datadog-sample-app"
    namespace = var.app_namespace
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

resource "kubernetes_service" "frontend_lb" {
  count      = local.deploy_app ? 1 : 0
  depends_on = [kubernetes_namespace.app]

  metadata {
    name      = "datadog-sample-app-lb"
    namespace = var.app_namespace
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

resource "kubernetes_namespace" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  metadata {
    name = "datadog"
  }
}

resource "kubernetes_secret" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  metadata {
    name      = "datadog-secret"
    namespace = kubernetes_namespace.datadog[0].metadata[0].name
  }
  type = "Opaque"
  data = {
    api-key = var.datadog_api_key
  }
}

resource "kubernetes_service_account" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  metadata {
    name      = "datadog-agent"
    namespace = kubernetes_namespace.datadog[0].metadata[0].name
  }
}

resource "kubernetes_cluster_role" "datadog" {
  count = local.deploy_datadog ? 1 : 0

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

resource "kubernetes_cluster_role_binding" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  metadata {
    name = "datadog-agent"
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role.datadog[0].metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.datadog[0].metadata[0].name
    namespace = kubernetes_namespace.datadog[0].metadata[0].name
  }
}

resource "kubernetes_daemonset" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  metadata {
    name      = "datadog-agent"
    namespace = kubernetes_namespace.datadog[0].metadata[0].name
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
        service_account_name = kubernetes_service_account.datadog[0].metadata[0].name
        host_network         = true
        dns_policy           = "ClusterFirstWithHostNet"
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
                name = kubernetes_secret.datadog[0].metadata[0].name
                key  = "api-key"
              }
            }
          }
          env {
            name  = "DD_SITE"
            value = var.datadog_site
          }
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
            name  = "DD_DOGSTATSD_NON_LOCAL_TRAFFIC"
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

resource "helm_release" "groundcover" {
  count = var.groundcover_ingestion_key != "" ? 1 : 0

  repository       = "https://helm.groundcover.com"
  chart            = "groundcover"
  name             = "groundcover"
  namespace        = "groundcover"
  create_namespace = true
  wait             = false

  values = [
    yamlencode({
      global = {
        groundcover_token = var.groundcover_ingestion_key
        backend = {
          enabled = false
        }
        ingress = {
          site = var.groundcover_site
        }
      }
      clusterId = var.cluster_name
      "custom-metrics" = {
        enabled = true
      }
      vector = {
        replicaCount = 1
      }
      # Must be agent.sensor, not a top-level sensor key: the chart builds the sensor
      # config from .Values.agent.sensor (templates/agent/config/sensor/config.yaml).
      # A top-level "sensor" block is silently ignored.
      agent = {
        sensor = {
          # Every mock LLM call is seen twice: once by eBPF (real 401 to api.openai.com, so
          # no token counts) and once as the app's own Datadog span (synthetic tokens and
          # cost). Drop the eBPF copy so the AI Observability view shows one span per call,
          # and specifically keeps the copy that carries usage and cost.
          #
          # source is matched case-insensitively on purpose: the docs describe the value as
          # "ebpf" while query results render it as "eBPF".
          tracesStaticOttlRules = [
            {
              ruleName               = "drop_ebpf_genai_spans"
              conditionLogicOperator = "and"
              conditions = [
                "IsMatch(source, \"(?i)^ebpf$\")",
                "protocol_type == \"gen_ai\"",
              ]
              statements = [
                "set(drop, true)",
              ]
              statementsErrorMode = "ignore"
            },
          ]
        }
      }
    })
  ]
}
