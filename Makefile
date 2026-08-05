.PHONY: help configure init-config build run run-datadog docker-build docker-run deploy clean test port-forward deploy-aws deploy-gcp deploy-azure deploy-aws-app deploy-gcp-app deploy-azure-app deploy-eks deploy-eks-app teardown-aws teardown-gcp teardown-azure teardown-eks init-aws init-gcp init-azure plan-aws plan-gcp plan-azure outputs-aws outputs-gcp outputs-azure kubeconfig-aws kubeconfig-gcp kubeconfig-azure fmt-terraform validate-terraform generate-traces verify-groundcover

TF_COMMON_ARGS = $(shell [ -f terraform/common.tfvars ] && printf '%s' "-var-file=../common.tfvars")
TF_FORMAT_FILES = $(shell git ls-files 'terraform/**/*.tf'; git ls-files --others --exclude-standard 'terraform/**/*.tf')

help:
	@echo "Local targets:"
	@echo "  make build | run | run-datadog | docker-build | docker-run | clean"
	@echo "  make deploy | port-forward | generate-traces | verify-groundcover"
	@echo ""
	@echo "Config:"
	@echo "  make configure          # interactively create ignored tfvars files"
	@echo "  make init-config        # create ignored tfvars files from examples if missing"
	@echo "  or copy terraform/<cloud>/terraform.tfvars.full.example to terraform/<cloud>/terraform.tfvars"
	@echo ""
	@echo "AWS:"
	@echo "  make deploy-aws | deploy-aws-app | teardown-aws"
	@echo "  make init-aws | plan-aws | outputs-aws | kubeconfig-aws"
	@echo ""
	@echo "GCP:"
	@echo "  make deploy-gcp | deploy-gcp-app | teardown-gcp"
	@echo "  make init-gcp | plan-gcp | outputs-gcp | kubeconfig-gcp"
	@echo ""
	@echo "Azure:"
	@echo "  make deploy-azure | deploy-azure-app | teardown-azure"
	@echo "  make init-azure | plan-azure | outputs-azure | kubeconfig-azure"
	@echo ""
	@echo "Validation:"
	@echo "  make fmt-terraform | validate-terraform"

# Prompt for cloud, shared keys, and cloud-specific deploy values.
configure:
	bash scripts/configure-cloud.sh

# Create local ignored tfvars files without overwriting existing values.
init-config:
	@test -f terraform/common.tfvars || cp terraform/common.tfvars.example terraform/common.tfvars
	@test -f terraform/aws/terraform.tfvars || cp terraform/aws/terraform.tfvars.example terraform/aws/terraform.tfvars
	@test -f terraform/gcp/terraform.tfvars || cp terraform/gcp/terraform.tfvars.example terraform/gcp/terraform.tfvars
	@test -f terraform/azure/terraform.tfvars || cp terraform/azure/terraform.tfvars.example terraform/azure/terraform.tfvars
	@echo "Created missing ignored tfvars files. Edit terraform/common.tfvars and the cloud root you plan to deploy."

# Build the application
build:
	go build -o bin/server .

# Run locally
run: build
	./bin/server

# Run with Datadog agent (set DD_AGENT_HOST to your agent host)
run-datadog: build
	DD_AGENT_HOST=localhost DD_ENV=local DD_VERSION=1.0.0 ./bin/server

# Build Docker image (build binary on host for linux/amd64, then copy into image)
docker-build:
	CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="-s -w" -o server . && docker build -t datadog-sample-app:latest . && rm -f server

# Run Docker container
docker-run:
	docker run -p 8080:8080 \
		-e DD_AGENT_HOST=host.docker.internal \
		-e DD_ENV=local \
		-e DD_VERSION=1.0.0 \
		datadog-sample-app:latest

# Deploy to any existing Kubernetes cluster using plain manifests.
# Create the Datadog secret first if you apply k8s/datadog-agent.yaml.
deploy:
	kubectl apply -f k8s/datadog-agent.yaml
	kubectl apply -f k8s/namespace.yaml
	kubectl apply -f k8s/deployment.yaml
	kubectl apply -f k8s/microservices.yaml
	kubectl apply -f k8s/service.yaml

# Clean build artifacts
clean:
	rm -rf bin/
	go clean

# Test APIs (requires app to be running)
test:
	@echo "Testing health endpoint..."
	curl -s http://localhost:8080/api/health | jq .
	@echo "\nTesting users endpoint..."
	curl -s http://localhost:8080/api/users | jq .
	@echo "\nTesting products endpoint..."
	curl -s http://localhost:8080/api/products | jq .

# Port forward to access app in Kubernetes (service is in namespace datadog-sample-app)
port-forward:
	kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80

# Deploy cloud infrastructure and shared Kubernetes app layer.
deploy-aws:
	bash scripts/deploy-aws.sh

deploy-gcp:
	bash scripts/deploy-gcp.sh

deploy-azure:
	bash scripts/deploy-azure.sh

# Finish app deploy when cluster and registry already exist.
deploy-aws-app:
	bash scripts/deploy-aws-app-only.sh

deploy-gcp-app:
	bash scripts/deploy-gcp-app-only.sh

deploy-azure-app:
	bash scripts/deploy-azure-app-only.sh

# Backward-compatible EKS aliases.
deploy-eks: deploy-aws
deploy-eks-app: deploy-aws-app

# Tear down cloud infrastructure and shared Kubernetes resources.
teardown-aws:
	bash scripts/teardown-aws.sh

teardown-gcp:
	bash scripts/teardown-gcp.sh

teardown-azure:
	bash scripts/teardown-azure.sh

# Backward-compatible EKS alias.
teardown-eks: teardown-aws

# Terraform init helpers.
init-aws:
	terraform -chdir=terraform/aws init

init-gcp:
	terraform -chdir=terraform/gcp init

init-azure:
	terraform -chdir=terraform/azure init

# Terraform plan helpers. terraform/common.tfvars is included automatically when present.
plan-aws:
	terraform -chdir=terraform/aws plan $(TF_COMMON_ARGS)

plan-gcp:
	terraform -chdir=terraform/gcp plan $(TF_COMMON_ARGS)

plan-azure:
	terraform -chdir=terraform/azure plan $(TF_COMMON_ARGS)

# Print cloud root outputs, including registry_url, app_image, and kubeconfig command.
outputs-aws:
	terraform -chdir=terraform/aws output

outputs-gcp:
	terraform -chdir=terraform/gcp output

outputs-azure:
	terraform -chdir=terraform/azure output

# Print the command used to configure kubectl for each managed cluster.
kubeconfig-aws:
	terraform -chdir=terraform/aws output -raw configure_kubeconfig_command

kubeconfig-gcp:
	terraform -chdir=terraform/gcp output -raw configure_kubeconfig_command

kubeconfig-azure:
	terraform -chdir=terraform/azure output -raw configure_kubeconfig_command

fmt-terraform:
	terraform fmt $(TF_FORMAT_FILES)

validate-terraform:
	terraform -chdir=terraform/aws init -backend=false -input=false
	terraform -chdir=terraform/aws validate
	terraform -chdir=terraform/gcp init -backend=false -input=false
	terraform -chdir=terraform/gcp validate
	terraform -chdir=terraform/azure init -backend=false -input=false
	terraform -chdir=terraform/azure validate

# Generate traces by hitting APIs.
# Examples:
#   make generate-traces
#   BASE_URL=http://your-load-balancer-hostname LOOPS=10 make generate-traces
generate-traces:
	bash scripts/generate-traces.sh "$${BASE_URL:-http://localhost:8080}" "$${LOOPS:-5}"

# Verify Groundcover sensor is running and agent can reach it (requires kubectl context)
verify-groundcover:
	bash scripts/verify-groundcover.sh
