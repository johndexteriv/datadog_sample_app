.PHONY: build run docker-build docker-run deploy deploy-eks teardown-aws clean test generate-traces

# Build the application
build:
	mvn clean package

# Run locally
run:
	java -jar target/sample-app-1.0.0.jar

# Run with Datadog agent (requires DD_AGENT_HOST env var)
run-datadog:
	java -javaagent:dd-java-agent.jar \
		-Ddd.service=datadog-sample-app \
		-Ddd.env=local \
		-Ddd.version=1.0.0 \
		-Ddd.trace.enabled=true \
		-Ddd.logs.injection=true \
		-jar target/sample-app-1.0.0.jar

# Build Docker image
docker-build:
	docker build -t datadog-sample-app:latest .

# Run Docker container
docker-run:
	docker run -p 8080:8080 \
		-e DD_AGENT_HOST=host.docker.internal \
		-e DD_ENV=local \
		-e DD_VERSION=1.0.0 \
		datadog-sample-app:latest

# Deploy to Kubernetes (uses image in k8s/deployment.yaml; for EKS use push-ecr to build/push and deploy app)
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
	mvn clean
	rm -f dd-java-agent.jar

# Download Datadog Java agent
download-agent:
	curl -Lo dd-java-agent.jar https://dtdg.co/latest-java-tracer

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

# Tear down all AWS infrastructure (EKS, VPC, ECR, K8s resources)
teardown-aws:
	bash scripts/teardown-aws.sh

# Generate traces by hitting APIs (BASE_URL default: http://localhost:8080, LOOPS default: 5)
# EKS: make port-forward (in another terminal), then make generate-traces
generate-traces:
	bash scripts/generate-traces.sh http://localhost:8080 5
