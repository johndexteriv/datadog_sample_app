# Terraform: Cloud Infrastructure + Shared Kubernetes App

Terraform is split into two layers:

- Cloud-specific roots:
  - `aws/`: EKS, ECR, and VPC
  - `gcp/`: GKE, Artifact Registry, and VPC
  - `azure/`: AKS, ACR, and VNet
- Shared Kubernetes module:
  - `modules/kubernetes-app/`: app deployments, microservices, Datadog Agent, and groundcover

Each cloud root exposes the same core outputs:

- `cluster_name`
- `registry_url`
- `app_image`
- `configure_kubeconfig_command`

## Quick Start

From the repo root:

```bash
make deploy-aws
make deploy-gcp
make deploy-azure
```

Each deploy target runs the same flow:

1. Apply the cloud root with `app_image=""` to create the cluster and registry.
2. Build and push `datadog-sample-app:latest` to the cloud registry.
3. Apply the same root again with `app_image=<registry-url>:latest` to deploy the shared Kubernetes app layer.

## Configuration

Use the interactive prompt from the repo root:

```bash
make configure
```

It asks which cloud to configure, prompts for shared Datadog/groundcover/app values, and writes ignored local tfvars files.

Or use one standalone cloud var file:

```bash
cp terraform/aws/terraform.tfvars.full.example terraform/aws/terraform.tfvars
# Edit terraform/aws/terraform.tfvars, then run:
make deploy-aws
```

GCP and Azure have matching standalone examples:

```bash
cp terraform/gcp/terraform.tfvars.full.example terraform/gcp/terraform.tfvars
cp terraform/azure/terraform.tfvars.full.example terraform/azure/terraform.tfvars
```

When the selected cloud root's `terraform.tfvars` contains shared values such as `datadog_api_key`, the deploy scripts skip `terraform/common.tfvars`.

Or copy the shared example for cloud-agnostic runtime and observability values:

```bash
cp terraform/common.tfvars.example terraform/common.tfvars
```

Use `terraform/common.tfvars` for values that should behave the same on every cloud:

- `environment`
- `datadog_api_key`
- `datadog_site`
- `groundcover_ingestion_key`
- `groundcover_site`
- `app_image`
- `app_replicas`

Then copy the relevant cloud-specific example:

```bash
cp terraform/aws/terraform.tfvars.example terraform/aws/terraform.tfvars
cp terraform/gcp/terraform.tfvars.example terraform/gcp/terraform.tfvars
cp terraform/azure/terraform.tfvars.example terraform/azure/terraform.tfvars
```

Real `terraform.tfvars` files and `terraform/common.tfvars` are ignored and should not be committed.

Common behavior across all clouds:

- `datadog_api_key` set: deploys the Datadog Agent.
- `datadog_api_key` empty: skips the Datadog Agent.
- `groundcover_ingestion_key` set: deploys the groundcover Helm release.
- `groundcover_ingestion_key` empty: skips groundcover.
- `app_image` empty: creates infrastructure and shared namespaces only.
- `app_image` set: deploys the frontend plus catalog, inventory, payment, and shipping services.

## Manual Terraform

Run Terraform from the selected cloud root:

```bash
cd terraform/aws
terraform init
terraform apply -var-file=../common.tfvars -var="app_image="
terraform output -raw registry_url
terraform output -raw configure_kubeconfig_command
```

Use `terraform/gcp` or `terraform/azure` for those clouds. The Make targets and scripts pass `terraform/common.tfvars` automatically when it exists.

## Destroy

From the repo root:

```bash
make teardown-aws
make teardown-gcp
make teardown-azure
```

The old EKS aliases still work:

```bash
make deploy-eks
make deploy-eks-app
make teardown-eks
```
