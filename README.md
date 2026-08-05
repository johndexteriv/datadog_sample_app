# Datadog Sample Application (Go)

A sample Go application instrumented with Datadog **dd-trace-go** and **DogStatsD**. When deployed to Kubernetes, the app sends traces to the Datadog Agent on `8126` and custom metrics to DogStatsD on `8125`.

## Features

- **Web UI** – Browser UI to manage users, products, orders, view health and metrics (served at `/`).
- **5+ REST APIs** covering different use cases:
  - User Management API (`/api/users`)
  - Product Management API (`/api/products`)
  - Order Management API (`/api/orders`)
  - Checkout trace demo (`/api/checkout`) that calls frontend → catalog → inventory → payment → shipping
  - Health Check API (`/api/health`)
  - Metrics Demo API (`/api/metrics`)

- **Datadog APM and metrics**:
  - HTTP tracing via `dd-trace-go` chi middleware
  - Request and business metrics via `github.com/DataDog/datadog-go/v5/statsd`
  - Kubernetes-ready deployment with `DD_AGENT_HOST`, `DD_TRACE_AGENT_PORT`, and `DD_DOGSTATSD_PORT` set in the shared app layer

- **Cloud-agnostic Terraform layout** – Deploy AWS EKS/ECR/VPC, GCP GKE/Artifact Registry/VPC, or Azure AKS/ACR/VNet, then reuse the same Kubernetes app module for Datadog, groundcover, and the sample services (see [terraform/README.md](terraform/README.md)).

## Prerequisites

- Go 1.21 or higher
- Docker
- Terraform ≥ 1.5
- One cloud CLI for Terraform deployments: AWS CLI, Google Cloud CLI, or Azure CLI
- (For Kubernetes) A cluster or use Terraform to create EKS, GKE, or AKS
- Datadog account with API key

## Getting Started

### Option A: Run locally and use the UI

1. **Fetch dependencies and build**
   ```bash
   go mod tidy
   go build -o bin/server .
   ./bin/server
   ```
   Or: `make build && make run`
2. **Open the UI**  
   In your browser go to [http://localhost:8080](http://localhost:8080). Use the tabs to manage **Users**, **Products**, **Orders**, and view **Health** and **Metrics**.
3. **(Optional) Send traces and metrics to a local Datadog Agent**  
   Start a Datadog Agent with APM and DogStatsD enabled, then run the app with `DD_AGENT_HOST=localhost`, `DD_TRACE_AGENT_PORT=8126`, and `DD_DOGSTATSD_PORT=8125`.

### Option B: Deploy to AWS, GCP, or Azure with Terraform

1. **Choose a cloud and configure variables**
   ```bash
   make configure
   ```
   This prompts for `aws`, `gcp`, or `azure`, writes shared values like `datadog_api_key`, `groundcover_ingestion_key`, `environment`, and `app_replicas` to `terraform/common.tfvars`, then writes cloud infrastructure values to the selected cloud root.

   Or use one standalone cloud var file:
   ```bash
   cp terraform/aws/terraform.tfvars.full.example terraform/aws/terraform.tfvars
   # Edit terraform/aws/terraform.tfvars, then run: make deploy-aws
   ```
   GCP and Azure have matching files at `terraform/gcp/terraform.tfvars.full.example` and `terraform/azure/terraform.tfvars.full.example`.
   If the selected cloud root's `terraform.tfvars` contains shared values such as `datadog_api_key`, the deploy scripts skip `terraform/common.tfvars`.

   Or split shared and cloud-specific values manually:
   ```bash
   cp terraform/common.tfvars.example terraform/common.tfvars
   cp terraform/aws/terraform.tfvars.example terraform/aws/terraform.tfvars
   cp terraform/gcp/terraform.tfvars.example terraform/gcp/terraform.tfvars
   cp terraform/azure/terraform.tfvars.example terraform/azure/terraform.tfvars
   ```
   Put shared values in `terraform/common.tfvars`. Put only cloud infrastructure values in the selected cloud root.
2. **Deploy infrastructure, push the image, and deploy the app**
   ```bash
   make deploy-aws
   make deploy-gcp
   make deploy-azure
   ```
3. **Configure kubectl**
   ```bash
   terraform -chdir=terraform/aws output -raw configure_kubeconfig_command
   terraform -chdir=terraform/gcp output -raw configure_kubeconfig_command
   terraform -chdir=terraform/azure output -raw configure_kubeconfig_command
   ```
4. **Open the UI**
   - **LoadBalancer:** `kubectl get svc -n datadog-sample-app datadog-sample-app-lb` and open the EXTERNAL hostname in a browser.
   - **Port-forward:** `kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80` then open [http://localhost:8080](http://localhost:8080).

Full Terraform steps and variables: **[terraform/README.md](terraform/README.md)**.

### Option C: Use plain Kubernetes manifests

If you already have a cluster (minikube, kind, or cloud), use the YAML in `k8s/`: set your Datadog API key in `k8s/datadog-agent.yaml`, then apply `k8s/datadog-agent.yaml`, `k8s/deployment.yaml`, `k8s/microservices.yaml`, and `k8s/service.yaml`. See [Kubernetes Deployment (plain manifests)](#kubernetes-deployment-plain-manifests) below.

---

## Project Structure

```
datadog_sample_app/
├── main.go                          # Entry point, tracer & server
├── internal/
│   ├── handlers/                    # HTTP handlers (users, products, orders, health, metrics)
│   ├── models/                      # User, Product, Order
│   ├── server/                      # Chi router, static files, middleware
│   │   └── static/                  # Web UI (index.html, css/, js/)
│   └── store/                       # In-memory store
├── app/                             # Shared Kubernetes app layer notes
├── terraform/
│   ├── aws/                         # EKS, ECR, VPC
│   ├── gcp/                         # GKE, Artifact Registry, VPC
│   ├── azure/                       # AKS, ACR, VNet
│   ├── modules/kubernetes-app/      # Shared app, microservices, Datadog, groundcover
│   └── README.md
├── k8s/                             # Plain Kubernetes manifests
│   ├── namespace.yaml
│   ├── deployment.yaml
│   ├── service.yaml
│   ├── microservices.yaml                 # Catalog/inventory/payment/shipping services
│   └── datadog-agent.yaml           # Agent with dual-ship to Groundcover
├── Dockerfile
├── go.mod
└── README.md
```

## API Endpoints

### User Management
- `GET /api/users` - Get all users
- `GET /api/users/{id}` - Get user by ID
- `POST /api/users` - Create new user
- `PUT /api/users/{id}` - Update user
- `DELETE /api/users/{id}` - Delete user

### Product Management
- `GET /api/products` - Get all products
- `GET /api/products/{id}` - Get product by ID
- `POST /api/products` - Create new product
- `GET /api/products/search?query={query}` - Search products

### Order Management
- `GET /api/orders` - Get all orders
- `GET /api/orders/{id}` - Get order by ID
- `POST /api/orders` - Create new order
- `PUT /api/orders/{id}/status?status={status}` - Update order status

### Checkout Trace Demo
- `GET /api/checkout` - Generate a five-hop distributed trace across frontend, catalog, inventory, payment, and shipping services
- `POST /api/checkout` - Same behavior, useful for load generators that prefer POST traffic

### Health & Metrics
- `GET /api/health` - Health check
- `GET /api/health/ready` - Readiness probe
- `GET /api/health/live` - Liveness probe
- `GET /api/metrics/demo` - Demo metrics endpoint
- `POST /api/metrics/custom?name={name}&value={value}` - Create custom metric

## Local Development

### Build the Application

```bash
go mod tidy
go build -o bin/server .
# or: make build
```

### Run Locally

```bash
# Without Datadog agent (for basic testing)
./bin/server

# With Datadog agent (set DD_AGENT_HOST to agent host)
DD_AGENT_HOST=localhost DD_ENV=local ./bin/server
# or: make run-datadog
```

The application will be available at `http://localhost:8080`.

**Web UI:** Open `http://localhost:8080` in a browser to use the UI (Users, Products, Orders, Health, Metrics).

### Test the APIs

```bash
# Health check
curl http://localhost:8080/api/health

# Get all users
curl http://localhost:8080/api/users

# Create a user
curl -X POST http://localhost:8080/api/users \
  -H "Content-Type: application/json" \
  -d '{"name":"Test User","email":"test@example.com","role":"user"}'

# Get all products
curl http://localhost:8080/api/products

# Create an order
curl -X POST http://localhost:8080/api/orders \
  -H "Content-Type: application/json" \
  -d '{"userId":1,"productIds":[1,2],"totalAmount":1029.98,"status":"pending"}'
```

## Docker Build

### Build Docker Image

```bash
docker build -t datadog-sample-app:latest .
```

### Run Docker Container

```bash
docker run -p 8080:8080 \
  -e DD_AGENT_HOST=host.docker.internal \
  -e DD_ENV=local \
  -e DD_VERSION=1.0.0 \
  datadog-sample-app:latest
```

## Deploy to Managed Kubernetes (Terraform)

Use Terraform to provision cloud-specific infrastructure, then deploy the shared Kubernetes app layer.

1. **AWS:** `make deploy-aws` creates EKS, ECR, VPC, pushes the app image, and deploys the shared app layer.
2. **GCP:** `make deploy-gcp` creates GKE, Artifact Registry, VPC, pushes the app image, and deploys the shared app layer.
3. **Azure:** `make deploy-azure` creates AKS, ACR, VNet, pushes the app image, and deploys the shared app layer.
4. **Access UI:** `kubectl get svc -n datadog-sample-app datadog-sample-app-lb` for LoadBalancer hostname, or `kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80` and open `http://localhost:8080`.

See **[terraform/README.md](terraform/README.md)** for full steps and variable reference.

---

## Makefile Deployment and Teardown Targets

Run these from the repository root. If you authenticate to AWS with SAML, wrap AWS/Terraform targets with `saml2aws exec --`, for example `saml2aws exec -- make deploy-aws`.

### Local App and Image Targets

```bash
# Build the Go binary locally
make build

# Run the app locally without a Datadog Agent
make run

# Run locally and send traces/metrics to a local Datadog Agent
make run-datadog

# Build the local Docker image
make docker-build

# Run the local Docker image
make docker-run

# Remove local build artifacts
make clean
```

### Existing Kubernetes Cluster Targets

```bash
# Apply Datadog Agent, namespace, frontend, microservices, and frontend service
make deploy

# Port-forward the frontend service to localhost:8080
make port-forward

# Generate sample API traffic against localhost:8080
make generate-traces

# Generate traces against a deployed LoadBalancer
BASE_URL=http://your-load-balancer-hostname LOOPS=10 make generate-traces

# Run basic local API checks
make test

# Verify the groundcover sensor and Datadog Agent connectivity
make verify-groundcover
```

`make deploy` uses the plain manifests and is intended for an existing cluster. It applies the frontend plus the catalog, inventory, payment, and shipping services.

### Terraform Cloud Targets

```bash
# Create cloud infra, optional observability components, build/push image, and deploy the app
make deploy-aws
make deploy-gcp
make deploy-azure

# Rebuild/push the app image and re-apply the app when cluster/registry already exist
make deploy-aws-app
make deploy-gcp-app
make deploy-azure-app

# Backward-compatible EKS aliases
make deploy-eks
make deploy-eks-app
```

Use the app-only targets when a previous full deploy was interrupted after cluster/registry creation or when you only need to roll out application code changes.

### Destroy Targets

```bash
# Destroy Terraform-managed cloud infrastructure and shared Kubernetes resources
make teardown-aws
make teardown-gcp
make teardown-azure

# Backward-compatible EKS alias
make teardown-eks
```

Do not delete Terraform state before running a teardown target. Terraform needs state to know which cloud and Kubernetes resources to destroy.

## Kubernetes Deployment (plain manifests)

If you prefer to use the raw Kubernetes manifests (e.g. on an existing cluster):

### Prerequisites

1. **Get your Datadog API Key**:
   - Log in to Datadog
   - Navigate to Organization Settings > API Keys
   - Create or copy an API key

2. **Update Datadog Agent Configuration**:
   - Edit `k8s/datadog-agent.yaml`
   - Replace `<YOUR_DATADOG_API_KEY>` with your actual API key (in two places)

### Deploy Datadog Agent

```bash
# Create namespace and deploy Datadog Agent
kubectl apply -f k8s/datadog-agent.yaml

# Verify Datadog Agent is running
kubectl get pods -n datadog
```

### Deploy the Application

```bash
# Build and push Docker image (adjust registry as needed)
docker build -t your-registry/datadog-sample-app:latest .
docker push your-registry/datadog-sample-app:latest

# Update deployment.yaml with your image if using a registry
# Or use local image with minikube/kind

# Deploy the application
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/microservices.yaml

# Verify deployment
kubectl get deployments
kubectl get pods -l app=datadog-sample-app
kubectl get svc datadog-sample-app
```

### Access the Application

```bash
# Port forward to access locally
kubectl port-forward svc/datadog-sample-app 8080:80

# Or expose via LoadBalancer/Ingress
# Update service.yaml to type: LoadBalancer if needed
```

### Test in Kubernetes

```bash
# Get service URL
kubectl get svc datadog-sample-app

# Test health endpoint
curl http://<service-ip>/api/health

# Or use port-forward
curl http://localhost:8080/api/health
```

## Datadog Configuration

### Environment Variables

The application uses the following Datadog environment variables:

- `DD_AGENT_HOST`: Datadog agent host (default: localhost)
- `DD_SERVICE`: Service name (default: datadog-sample-app)
- `DD_ENV`: Environment (default: production)
- `DD_VERSION`: Application version (default: 1.0.0)
- `DD_LOGS_INJECTION`: Enable log correlation (default: true)
- `DD_TRACE_ENABLED`: Enable APM tracing (default: true)
- `DD_PROFILING_ENABLED`: Enable profiling (default: true)
- `DD_RUNTIME_METRICS_ENABLED`: Enable runtime metrics (default: true)
- `DD_TRACE_ANALYTICS_ENABLED`: Enable trace analytics (default: true)

### Datadog Agent Configuration

The Datadog Agent is configured to:
- Collect APM traces on port 8126
- Collect metrics via DogStatsD on port 8125
- Collect logs from all containers
- Monitor Kubernetes cluster

Terraform uses the following key-driven behavior:

```text
datadog_api_key set              -> Datadog Agent deploys
datadog_api_key empty            -> Datadog Agent is skipped
groundcover_ingestion_key set    -> groundcover Helm release deploys
groundcover_ingestion_key empty  -> groundcover is skipped
```

The Datadog Agent is configured for dual-shipping to groundcover with these additional endpoints:

```text
DD_APM_ADDITIONAL_ENDPOINTS -> groundcover-sensor:8126
DD_ADDITIONAL_ENDPOINTS     -> groundcover-custom-metrics:8429/datadog
```

### Dual shipping to Groundcover

To send the same traces and metrics from the Datadog Agent to **Groundcover** as well as Datadog, configure the agent’s additional endpoints on the Datadog Agent, not in the app. In this repo the agent is defined in `k8s/datadog-agent.yaml` for plain Kubernetes and `terraform/modules/kubernetes-app` for Terraform deployments. The agent uses `DD_APM_ADDITIONAL_ENDPOINTS` and `DD_ADDITIONAL_ENDPOINTS` with `groundcover-nokeyneeded` per Groundcover docs. **Checklist:** (1) Set `datadog_api_key` in `terraform/common.tfvars` for Terraform or create the `datadog-secret` for plain Kubernetes. (2) Set `groundcover_ingestion_key` in `terraform/common.tfvars` if Terraform should install groundcover. (3) Deploy with `make deploy-aws`, `make deploy-gcp`, `make deploy-azure`, or `make deploy` for an existing cluster. (4) Generate traffic with `make generate-traces` locally or `BASE_URL=http://your-load-balancer-hostname make generate-traces` for a deployed LoadBalancer.

### Viewing Data in Datadog

After deployment, you can view:

1. **APM Traces**: Navigate to APM > Traces in Datadog UI
2. **Metrics**: Navigate to Metrics > Explorer
3. **Logs**: Navigate to Logs > Explorer
4. **Service Map**: Navigate to APM > Service Map

## Troubleshooting

### Application Not Starting

```bash
# Check pod logs
kubectl logs -l app=datadog-sample-app

# Check pod status
kubectl describe pod -l app=datadog-sample-app
```

### Datadog Agent Issues

```bash
# Check Datadog Agent logs
kubectl logs -n datadog -l app=datadog-agent

# Check agent status
kubectl exec -n datadog -it <agent-pod-name> -- agent status
```

### No Traces in Datadog

1. Verify Datadog API key is correct
2. Check that `DD_AGENT_HOST` points to the Datadog agent
3. Verify agent is receiving traces: `kubectl logs -n datadog -l app=datadog-agent | grep trace`
4. Check application logs for Datadog connection errors

### Datadog Agent 403 "API Key invalid" / No traces in Groundcover

When the agent is configured for **single shipping to Groundcover** (DD_APM_DD_URL / DD_DD_URL point to Groundcover), a **403 "API Key invalid"** usually means one of:

1. **Groundcover sensor not installed** – The agent sends to `groundcover-sensor` and `groundcover-custom-metrics` in the cluster. If those services don’t exist, the agent may hit Datadog’s default intake and get 403 for the placeholder key. **Fix (Terraform):** Set `groundcover_ingestion_key` in `terraform/common.tfvars` and run Terraform from the selected cloud root; Terraform will install the Groundcover Helm chart. Then restart the agent: `kubectl rollout restart daemonset/datadog-agent -n datadog`, generate traffic, and check the Groundcover UI. For non-Terraform clusters, see [helm/groundcover-sensor/README.md](helm/groundcover-sensor/README.md) and [Groundcover: Shipping from the DataDog Agent](https://docs.groundcover.com/integrations/data-sources/datadog/shipping-from-the-datadog-agent).

2. **Custom-metrics endpoint rejecting the placeholder key** – Some setups require a real Groundcover ingestion key for the metrics endpoint. **Fix:** Create a **Third Party** [ingestion key](https://docs.groundcover.com/use-groundcover/remote-access-and-apis/ingestion-keys) in Groundcover (Settings → Access → Ingestion Keys; type = Third Party for Datadog agent), then set it in the agent secret:
   - **Terraform:** `export TF_VAR_groundcover_ingestion_key="gcik_..."` and run `terraform apply` in `terraform/aws`, `terraform/gcp`, or `terraform/azure`.
   - **k8s:** `kubectl create secret generic datadog-secret -n datadog --from-literal=api-key='gcik_...' --dry-run=client -o yaml | kubectl apply -f -`

3. **Verify connectivity from the agent to Groundcover:** From a Datadog agent pod: `kubectl exec -n datadog -it <agent-pod> -- wget -qO- http://groundcover-sensor.groundcover.svc.cluster.local:8126/info` (or check that the `groundcover` namespace and `groundcover-sensor` service exist: `kubectl get svc -n groundcover`).

4. **Forwarder / [container] 403 persist:** The main forwarder (metrics, events) and process/container collectors send to `DD_DD_URL` (Groundcover custom-metrics). That endpoint rejects the placeholder key. You **must** set a **real Groundcover ingestion key** in the secret: create a **Third Party** key at Settings → Access → Ingestion Keys (type = Third Party for the Datadog agent), then restart the agent: `kubectl rollout restart daemonset/datadog-agent -n datadog`. Verify the secret: `kubectl get secret datadog-secret -n datadog -o jsonpath='{.data.api-key}' | base64 -d`.

5. **If single shipping still doesn’t work: switch to dual shipping.** With dual shipping, the **primary** intake is Datadog (real Datadog API key → no 403), and Groundcover is an **additional** endpoint (traces and optionally metrics). You get traces in both places and can confirm in Datadog first. See **[docs/DUAL_SHIPPING_GROUNDCOVER.md](docs/DUAL_SHIPPING_GROUNDCOVER.md)** for full steps. Summary: (1) Set `datadog-secret` to your **Datadog** API key (not Groundcover). (2) Remove or do not set `DD_APM_DD_URL` and `DD_DD_URL` so the agent uses Datadog’s default intake. (3) Add `DD_APM_ADDITIONAL_ENDPOINTS='{"http://groundcover-sensor.groundcover.svc.cluster.local:8126": ["apikey"]}'` and `DD_ADDITIONAL_ENDPOINTS='{"http://groundcover-custom-metrics.groundcover.svc.cluster.local:8429/datadog": ["apikey"]}'` so the same data is also sent to Groundcover (placeholder `"apikey"` is fine for dual ship). Restart the agent after changing env or secret.

### Network Connectivity

```bash
# Test connectivity from app pod to agent
kubectl exec -it <app-pod-name> -- nc -zv <agent-host> 8126

# Check if agent is listening
kubectl exec -n datadog -it <agent-pod-name> -- netstat -tlnp | grep 8126
```

## Customization

### Adding More APIs

1. Add handlers in `internal/handlers/` and routes in `internal/server/server.go`
2. Use `tracer.SpanFromContext` or chi middleware for custom spans
3. Use the injected `statsd.Client` for custom metrics (DogStatsD)
4. Use `log/slog` for structured logging

### Changing Service Name

Update the following:
- `main.go`: default in `getEnv("DD_SERVICE", ...)`
- `k8s/deployment.yaml`: `DD_SERVICE` environment variable
- Terraform `kubernetes.tf`: `DD_SERVICE` env var

## Resources

- [Datadog Go Tracer](https://docs.datadoghq.com/tracing/setup_overview/setup/go/)
- [Datadog Kubernetes Integration](https://docs.datadoghq.com/agent/kubernetes/)
- [Dual shipping to Groundcover](docs/DUAL_SHIPPING_GROUNDCOVER.md)

## License

This is a sample application for demonstration purposes.
