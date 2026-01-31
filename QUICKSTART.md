# Quick Start Guide

## Prerequisites Check

- [ ] Java 17+ installed (`java -version`)
- [ ] Maven 3.6+ installed (`mvn -version`)
- [ ] Docker installed (`docker --version`)
- [ ] Kubernetes cluster running (`kubectl cluster-info`)
- [ ] Datadog API key ready

## Quick Start Steps

### 1. Build the Application

```bash
mvn clean package
```

### 2. Test Locally (Optional)

```bash
java -jar target/sample-app-1.0.0.jar
# In another terminal:
curl http://localhost:8080/api/health
```

### 3. Build Docker Image

```bash
docker build -t datadog-sample-app:latest .
```

### 4. Configure Datadog Agent

Edit `k8s/datadog-agent.yaml` and replace `<YOUR_DATADOG_API_KEY>` with your actual API key in:
- Line ~60: `value: <YOUR_DATADOG_API_KEY>` (in ConfigMap)
- Line ~120: `api-key: <YOUR_DATADOG_API_KEY>` (in Secret)

### 5. Deploy to Kubernetes

```bash
# Deploy Datadog Agent
kubectl apply -f k8s/datadog-agent.yaml

# Wait for agent to be ready
kubectl wait --for=condition=ready pod -l app=datadog-agent -n datadog --timeout=120s

# Deploy the application
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml

# Check status
kubectl get pods -l app=datadog-sample-app
```

### 6. Access the Application

```bash
# Port forward
kubectl port-forward svc/datadog-sample-app 8080:80

# Test
curl http://localhost:8080/api/health
```

### 7. Verify Datadog Integration

1. Go to Datadog UI
2. Navigate to **APM > Traces** - you should see traces
3. Navigate to **Logs > Explorer** - you should see logs
4. Navigate to **Metrics > Explorer** - search for `sample_app.requests`

## API Quick Test

```bash
# Health
curl http://localhost:8080/api/health

# Users
curl http://localhost:8080/api/users

# Products
curl http://localhost:8080/api/products

# Create Order
curl -X POST http://localhost:8080/api/orders \
  -H "Content-Type: application/json" \
  -d '{"userId":1,"productIds":[1],"totalAmount":99.99,"status":"pending"}'

# Metrics
curl http://localhost:8080/api/metrics/demo
```

## Troubleshooting

### Pods not starting
```bash
kubectl describe pod -l app=datadog-sample-app
kubectl logs -l app=datadog-sample-app
```

### Datadog Agent issues
```bash
kubectl logs -n datadog -l app=datadog-agent
kubectl exec -n datadog -it <agent-pod> -- agent status
```

### No traces in Datadog
- Verify API key is correct
- Check agent logs for connection errors
- Verify `DD_AGENT_HOST` environment variable in deployment
