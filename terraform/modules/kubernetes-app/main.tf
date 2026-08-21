# Shared in-cluster layer for every cloud root: groundcover sensor, Datadog Agent, and
# the sample app, as three Helm releases.
#
# These deliberately reuse charts/datadog-sample-app and deploy/values/*.yaml, the same
# artifacts scripts/install.sh uses, so a Terraform deploy and a BYO-cluster deploy
# cannot drift apart. Previously this module re-implemented the app Deployments and the
# Agent DaemonSet in HCL, which had already diverged from the equivalent k8s/ manifests.

locals {
  # nonsensitive() because a value derived from a sensitive variable inherits its
  # sensitivity, and Terraform then refuses to expose these as root module outputs without
  # sensitive = true. Whether a component was deployed is not itself a secret, and marking
  # the outputs sensitive would redact exactly the information the operator needs. Only the
  # emptiness of each key is unwrapped here; the keys themselves stay sensitive.
  deploy_datadog     = nonsensitive(var.datadog_api_key != "")
  deploy_groundcover = nonsensitive(var.groundcover_ingestion_key != "")

  # path.root, not path.module: file() resolves relative to the root module's directory,
  # and every cloud root lives at terraform/<cloud>/, so this is the repo root either way.
  values_dir = "${path.root}/../../deploy/values"

  # Both dual-ship targets are the sensor on 8126; metrics differ only by the /datadog
  # path suffix.
  # ref: https://docs.groundcover.com/integrations/data-sources/datadog/shipping-from-the-datadog-agent
  #
  # Derived from the release name and namespace rather than hardcoded: the groundcover
  # chart prefixes its Service names with the release name, so a literal
  # "groundcover-sensor" silently breaks the moment the release is renamed.
  gc_sensor_endpoint  = "http://${var.groundcover_release}-sensor.${var.groundcover_namespace}.svc.cluster.local:8126"
  gc_metrics_endpoint = "${local.gc_sensor_endpoint}/datadog"
}

# ---------------------------------------------------------------------------
# 1. groundcover sensor
# ---------------------------------------------------------------------------

resource "helm_release" "groundcover" {
  count = local.deploy_groundcover ? 1 : 0

  name             = var.groundcover_release
  repository       = var.groundcover_chart_repository
  chart            = "groundcover"
  version          = var.groundcover_chart_version
  namespace        = var.groundcover_namespace
  create_namespace = true
  timeout          = 900

  values = [
    file("${local.values_dir}/groundcover.yaml"),
    yamlencode({
      global = {
        groundcover_token = var.groundcover_ingestion_key
        ingress = {
          site = var.groundcover_site
        }
      }
      clusterId = var.cluster_name
    }),
  ]
}

# ---------------------------------------------------------------------------
# 2. Datadog Agent
# ---------------------------------------------------------------------------

# The namespace and Secret are managed here rather than by the chart so the API key never
# enters Helm release values, where `helm get values` would expose it.
resource "kubernetes_namespace" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  metadata {
    name = var.datadog_namespace
  }
}

resource "kubernetes_secret" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  metadata {
    name      = var.datadog_secret_name
    namespace = kubernetes_namespace.datadog[0].metadata[0].name
  }
  type = "Opaque"
  data = {
    api-key = var.datadog_api_key
  }
}

resource "helm_release" "datadog" {
  count = local.deploy_datadog ? 1 : 0

  name       = var.datadog_release
  repository = var.datadog_chart_repository
  chart      = "datadog"
  version    = var.datadog_chart_version
  namespace  = kubernetes_namespace.datadog[0].metadata[0].name
  timeout    = 900

  values = [
    file("${local.values_dir}/datadog.yaml"),
    yamlencode(merge(
      {
        datadog = merge(
          {
            apiKeyExistingSecret = kubernetes_secret.datadog[0].metadata[0].name
            site                 = var.datadog_site
            clusterName          = var.cluster_name
            tags                 = ["env:${var.environment}"]
          },
          # Dual shipping is only meaningful when the sensor is actually installed.
          # jsonencode is required: these Agent settings are JSON-in-a-string, and Helm's
          # --set would parse the leading brace as a list literal and corrupt them.
          local.deploy_groundcover ? {
            envDict = {
              DD_APM_ADDITIONAL_ENDPOINTS = jsonencode({ (local.gc_sensor_endpoint) = ["groundcover-nokeyneeded"] })
              DD_ADDITIONAL_ENDPOINTS     = jsonencode({ (local.gc_metrics_endpoint) = ["groundcover-nokeyneeded"] })
            }
          } : {}
        )
      },
    )),
  ]

  # The Agent must not start before the sensor Service exists, or its first dual-ship
  # attempts fail with a 403 that reads like a Datadog credentials problem.
  depends_on = [helm_release.groundcover]
}

# ---------------------------------------------------------------------------
# 3. Sample app
# ---------------------------------------------------------------------------

resource "helm_release" "app" {
  name             = var.app_release
  chart            = var.app_chart
  version          = var.app_chart_is_oci ? var.app_chart_version : null
  namespace        = var.app_namespace
  create_namespace = true
  timeout          = 600
  wait             = true

  values = [
    yamlencode({
      image = {
        repository = var.app_image_repository
        tag        = var.app_image_tag
      }
      datadog = {
        env = var.environment
      }
      replicaOverrides = {
        frontend = var.app_replicas
      }
      service = {
        loadBalancer = {
          enabled = var.app_load_balancer_enabled
        }
      }
    }),
  ]

  # Without the Agent the app still serves traffic, it just reports nothing, so this is
  # ordering rather than a hard requirement.
  depends_on = [helm_release.datadog]
}
