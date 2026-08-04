# Groundcover sensor: install so Datadog agent can dual-ship traces to Groundcover.
# Only installed when groundcover_ingestion_key is set (e.g. in terraform.tfvars).
# Values match: global.groundcover_token, backend.enabled, ingress.site, clusterId = EKS cluster name.

provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name]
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
          site = "experiments.platform-dev.grcv.io"
        }
      }
      clusterId = var.cluster_name
      "custom-metrics" = {
        enabled = true
      }
      # Scale vector to 1 replica to avoid Pending on small node groups (vector requests 2Gi each)
      vector = {
        replicaCount = 1
      }
    })
  ]
}
