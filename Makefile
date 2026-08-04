.PHONY: build run docker-build docker-run deploy deploy-eks deploy-eks-app teardown-eks teardown-aws clean test generate-traces verify-groundcover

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

# Deploy to Kubernetes (apply agent, namespace, deployment, service)
deploy:
	kubectl apply -f k8s/datadog-agent.yaml
	kubectl apply -f k8s/namespace.yaml
	kubectl apply -f k8s/deployment.yaml
	kubectl apply -f k8s/service.yaml

# Push image to ECR and fix ImagePullBackOff (run from repo root; requires AWS CLI + Terraform ECR output)
push-ecr:
	bash scripts/push-ecr-and-update-deployment.sh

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

# Deploy EKS cluster and app (Terraform + build/push image + deploy app)
deploy-eks:
	bash scripts/deploy-all.sh

# Finish EKS app deploy when cluster exists but app/LoadBalancer do not (build, push, terraform apply)
deploy-eks-app:
	bash scripts/deploy-eks-app-only.sh

# Tear down EKS: destroy cluster, VPC, ECR, Datadog Agent, and sample app
teardown-eks:
	bash scripts/teardown-eks.sh

# Tear down all AWS infrastructure (EKS, VPC, ECR, K8s resources)
teardown-aws:
	bash scripts/teardown-aws.sh

# Generate traces by hitting APIs (BASE_URL default: http://localhost:8080, LOOPS default: 5)
# EKS: make port-forward (in another terminal), then make generate-traces
generate-traces:
	bash scripts/generate-traces.sh http://localhost:8080 5

# Verify Groundcover sensor is running and agent can reach it (requires kubectl + EKS context)
verify-groundcover:
	bash scripts/verify-groundcover.sh
