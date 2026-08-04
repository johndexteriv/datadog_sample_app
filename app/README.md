# Shared Kubernetes App Layer

The application layer is cloud-agnostic: the same container image runs on EKS, GKE, AKS, or any existing Kubernetes cluster.

Shared deployment options:

- Terraform module: `terraform/modules/kubernetes-app`
- Plain manifests: `k8s/`

The Terraform module owns:

- `datadog-sample-app` namespace
- frontend deployment and service
- catalog, inventory, payment, and shipping deployments and services
- optional Datadog Agent when `datadog_api_key` is set
- optional groundcover Helm release when `groundcover_ingestion_key` is set

Cloud-specific Terraform roots only create infrastructure and pass a cloud registry image into this layer.
