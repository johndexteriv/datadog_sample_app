#!/usr/bin/env bash
# Hit the app APIs to generate traces (for Datadog/Groundcover).
# Usage:
#   ./scripts/generate-traces.sh [BASE_URL] [LOOPS]
# Examples:
#   ./scripts/generate-traces.sh                    # localhost:8080, 1 run
#   ./scripts/generate-traces.sh http://localhost:8080 5
#   ./scripts/generate-traces.sh http://your-lb-hostname 10
set -e

BASE_URL="${1:-http://localhost:8080}"
LOOPS="${2:-1}"

echo "Generating traces: BASE_URL=$BASE_URL LOOPS=$LOOPS"
echo ""

for ((i=1; i<=LOOPS; i++)); do
  echo "--- Loop $i/$LOOPS ---"
  # Health
  curl -s -o /dev/null "${BASE_URL}/api/health"
  curl -s -o /dev/null "${BASE_URL}/api/health/ready"
  curl -s -o /dev/null "${BASE_URL}/api/health/live"
  # Users
  curl -s -o /dev/null "${BASE_URL}/api/users"
  USER_RESP=$(curl -s -X POST "${BASE_URL}/api/users" -H "Content-Type: application/json" \
    -d '{"name":"Trace User","email":"trace@example.com","role":"user"}')
  USER_ID=$(echo "$USER_RESP" | jq -r '.id // empty')
  if [ -n "$USER_ID" ]; then
    curl -s -o /dev/null "${BASE_URL}/api/users/${USER_ID}"
  fi
  # Products
  curl -s -o /dev/null "${BASE_URL}/api/products"
  PROD_RESP=$(curl -s -X POST "${BASE_URL}/api/products" -H "Content-Type: application/json" \
    -d '{"name":"Trace Product","description":"For traces","price":19.99,"stock":5}')
  PROD_ID=$(echo "$PROD_RESP" | jq -r '.id // empty')
  if [ -n "$PROD_ID" ]; then
    curl -s -o /dev/null "${BASE_URL}/api/products/${PROD_ID}"
    curl -s -o /dev/null "${BASE_URL}/api/products/search?query=Trace"
  fi
  # Orders (if we have user and product)
  if [ -n "$USER_ID" ] && [ -n "$PROD_ID" ]; then
    ORDER_RESP=$(curl -s -X POST "${BASE_URL}/api/orders" -H "Content-Type: application/json" \
      -d "{\"userId\":${USER_ID},\"productIds\":[${PROD_ID}],\"totalAmount\":19.99,\"status\":\"pending\"}")
    ORDER_ID=$(echo "$ORDER_RESP" | jq -r '.id // empty')
    if [ -n "$ORDER_ID" ]; then
      curl -s -o /dev/null "${BASE_URL}/api/orders"
      curl -s -o /dev/null "${BASE_URL}/api/orders/${ORDER_ID}"
      curl -s -o /dev/null -X PUT "${BASE_URL}/api/orders/${ORDER_ID}/status?status=completed"
    fi
  fi
  # Metrics
  curl -s -o /dev/null "${BASE_URL}/api/metrics/demo"
  curl -s -o /dev/null -X POST "${BASE_URL}/api/metrics/custom?name=trace.gen&value=1"
  # Actuator
  curl -s -o /dev/null "${BASE_URL}/actuator/health"
done

echo ""
echo "Done. Check your traces in Groundcover (or Datadog)."
echo "If the app is on EKS, use port-forward first: kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80"
echo "Then: ./scripts/generate-traces.sh http://localhost:8080 5"
