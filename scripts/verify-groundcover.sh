#!/usr/bin/env bash
# Verify Groundcover sensor is running and can receive data from the Datadog agent.
# Run from repo root with kubectl context set to your Kubernetes cluster.
set -euo pipefail

echo "=== 1. Groundcover namespace and pods ==="
kubectl get pods -n groundcover 2>/dev/null || { echo "Namespace groundcover not found. Install the sensor by setting groundcover_ingestion_key in terraform/common.tfvars and deploying a cloud root."; exit 1; }

echo ""
echo "=== 2. Groundcover services (sensor must exist for dual-ship) ==="
kubectl get svc -n groundcover 2>/dev/null || true

echo ""
echo "=== 3. Datadog namespace -> Groundcover sensor connectivity (8126) ==="
# Agent image often has no wget/nc; use a temporary curl pod in datadog namespace to test
if kubectl run verify-gc-conn --rm -i --restart=Never -n datadog --image=curlimages/curl:latest --overrides='{"spec":{"terminationGracePeriodSeconds":0}}' -- curl -sf --max-time 5 http://groundcover-sensor.groundcover.svc.cluster.local:8126/ 2>/dev/null; then
  echo "(connectivity OK: datadog namespace can reach groundcover-sensor:8126)"
else
  # Fallback: try agent pod with curl then wget (agent image may have neither)
  AGENT_POD=$(kubectl get pods -n datadog -l app=datadog-agent -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
  if [ -n "$AGENT_POD" ]; then
    if kubectl exec -n datadog "$AGENT_POD" -- curl -sf --max-time 5 http://groundcover-sensor.groundcover.svc.cluster.local:8126/ 2>/dev/null; then
      echo "(connectivity OK via agent curl)"
    elif kubectl exec -n datadog "$AGENT_POD" -- wget -qO- --timeout=5 http://groundcover-sensor.groundcover.svc.cluster.local:8126/ 2>/dev/null; then
      echo "(connectivity OK via agent wget)"
    else
      echo "Could not run curl/wget from agent (image has neither). Connectivity from datadog->sensor not verified."
    fi
  else
    echo "No Datadog agent pod found"
  fi
fi

echo ""
echo "=== 4. Groundcover sensor (trace receiver) logs ==="
SENSOR_POD=$(kubectl get pods -n groundcover -l app.kubernetes.io/component=sensor -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
if [ -z "$SENSOR_POD" ]; then
  SENSOR_POD=$(kubectl get pods -n groundcover --field-selector=status.phase=Running -o name 2>/dev/null | grep "groundcover-sensor-" | head -1 | sed 's|pod/||')
fi
if [ -z "$SENSOR_POD" ]; then
  SENSOR_POD=$(kubectl get pods -n groundcover -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
fi
if [ -n "$SENSOR_POD" ]; then
  echo "Pod: $SENSOR_POD (--tail=20)"
  kubectl logs -n groundcover "$SENSOR_POD" --tail=20 --all-containers=true 2>/dev/null || kubectl logs -n groundcover "$SENSOR_POD" --tail=20 2>/dev/null || echo "Could not get logs"
else
  echo "No sensor pod found"
fi

echo ""
echo "=== 5. Next: check Groundcover UI ==="
echo "  - Open https://app.groundcover.com (or your BYOC URL)"
echo "  - Confirm your clusterId appears"
echo "  - Check Traces / Log Explorer for data after generating app traffic"
