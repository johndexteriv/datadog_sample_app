# Terraform: EKS + Datadog Sample App

This Terraform configuration provisions:

- **VPC** with public/private subnets and NAT gateway
- **EKS cluster** with a managed node group
- **ECR repository** for the sample app image
- **Datadog Agent** DaemonSet on the cluster
- **Sample app** Deployment and Service (when `app_image` is set)
- **LoadBalancer** service for external access to the app UI

## Prerequisites

- [Terraform](https://www.terraform.io/downloads) >= 1.5
- [AWS CLI](https://aws.amazon.com/cli/) configured with credentials
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- Datadog API key

## Deploy everything (EKS + app) in one go

From the repo root, with AWS CLI and Docker available:

```bash
# Set required vars (e.g. TF_VAR_datadog_api_key or terraform.tfvars)
make deploy-eks
# Or run the script directly:
./scripts/deploy-all.sh
```

The script will: create EKS + ECR + Datadog Agent, build and push the app image to ECR, then deploy the app. After it finishes, run the printed `aws eks update-kubeconfig` command and use `kubectl get svc` to get the app URL.

## Quick Start (manual steps)

### 1. Set variables

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars and set:
# - datadog_api_key (or export TF_VAR_datadog_api_key)
# - aws_region, cluster_name, etc.
```

### 2. Build and push app image to ECR

From the repo root:

```bash
# Get ECR login (after first terraform apply)
aws ecr get-login-password --region <region> | docker login --username AWS --password-stdin <account>.dkr.ecr.<region>.amazonaws.com

# Build
docker build -t datadog-sample-app:latest .

# Tag for ECR (replace <account> and <region> with your values)
docker tag datadog-sample-app:latest <account>.dkr.ecr.<region>.amazonaws.com/datadog-sample-app:latest

# Push
docker push <account>.dkr.ecr.<region>.amazonaws.com/datadog-sample-app:latest
```

You can run `terraform apply` once **without** `app_image` to create EKS and ECR, then add `app_image` and apply again to deploy the app.

### 3. Apply Terraform

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

### 4. Configure kubectl

```bash
aws eks update-kubeconfig --region <region> --name <cluster_name>
# Or use the output:
terraform output -raw configure_kubectl
```

### 5. (Optional) Deploy the app if not done via Terraform

If you did not set `app_image` in Terraform:

- Build and push the image to the ECR URL from `terraform output ecr_repository_url`.
- Either set `app_image` in `terraform.tfvars` and run `terraform apply` again, or deploy with the manifests in `../k8s/` (update image in deployment.yaml to the ECR URL).

### 6. Get the app URL (UI)

If you deployed the app with Terraform (LoadBalancer service):

```bash
kubectl get svc -n datadog-sample-app datadog-sample-app-lb
# Use EXTERNAL-IP or hostname; open http://<hostname> in a browser
```

Or port-forward:

```bash
kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80
# Open http://localhost:8080
```

## Inputs

| Name | Description | Default |
|------|-------------|---------|
| aws_region | AWS region | us-east-1 |
| cluster_name | EKS cluster name | datadog-sample-app-eks |
| cluster_version | Kubernetes version | 1.28 |
| environment | Environment name | dev |
| datadog_api_key | Datadog API key | (required) |
| app_image | Full ECR image URL for the app | "" (omit to skip app deploy) |
| app_replicas | Number of app replicas | 2 |
| node_instance_types | EC2 types for node group | ["t3.medium"] |
| desired_size | Desired node count | 2 |
| min_size / max_size | Node group scaling | 1 / 4 |

## Outputs

- `cluster_name` – EKS cluster name
- `configure_kubectl` – Command to configure kubectl
- `ecr_repository_url` – ECR URL for the app image
- `app_namespace` – Namespace for the app
- `app_load_balancer_service` – Name of LoadBalancer service (use with `kubectl get svc` to get hostname)

## Destroy

```bash
terraform destroy
```

Note: Ensure the ECR repository is empty or use `force_delete`; the config sets `force_delete = true` on the ECR repo.
