#!/usr/bin/env bash
# Hit the app APIs to generate traces (for Datadog/Groundcover).
# Usage:
#   ./scripts/generate-traces.sh [BASE_URL] [LOOPS]
#   BASE_URL=http://your-lb-hostname LOOPS=10 make generate-traces
# Examples:
#   ./scripts/generate-traces.sh                    # localhost:8080, 1 run
#   ./scripts/generate-traces.sh http://localhost:8080 5
#   ./scripts/generate-traces.sh http://your-lb-hostname 10
set -euo pipefail

BASE_URL="${1:-${BASE_URL:-http://localhost:8080}}"
LOOPS="${2:-${LOOPS:-5}}"
BASE_URL="${BASE_URL%/}"

ENDPOINTS=(
  "/api/health"
  "/api/users"
  "/api/products"
  "/api/orders"
  "/api/checkout"
  "/api/metrics/demo"
)

hit_endpoint() {
  local endpoint="$1"
  local url="${BASE_URL}${endpoint}"
  local status

  status=$(curl -sS -o /dev/null -w "%{http_code}" "$url" || true)
  printf "  GET %-22s -> %s\n" "$endpoint" "$status"
}

echo "Generating traces: BASE_URL=$BASE_URL LOOPS=$LOOPS"
echo ""

for ((i=1; i<=LOOPS; i++)); do
  echo "--- Loop $i/$LOOPS ---"
  for endpoint in "${ENDPOINTS[@]}"; do
    hit_endpoint "$endpoint"
  done
done

echo ""
echo "Done. Check your traces in Groundcover (or Datadog)."
echo "If the app is on Kubernetes, use port-forward first: kubectl port-forward -n datadog-sample-app svc/datadog-sample-app 8080:80"
echo "Then: BASE_URL=http://localhost:8080 LOOPS=5 make generate-traces"
