#!/usr/bin/env bash
# Prove telemetry actually reached Datadog and groundcover, by querying their APIs.
#
#   ./scripts/e2e-verify.sh
#   ./scripts/e2e-verify.sh --no-traffic     # assert only, generate nothing
#   ./scripts/e2e-verify.sh --window 30      # look back 30 minutes
#
# This is the only check that covers the whole path. `helm test` proves the services can
# reach each other inside the cluster; it says nothing about whether a backend stored
# anything. Exits non-zero if any assertion fails.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/load-env.sh
source "$REPO_ROOT/scripts/load-env.sh"

GENERATE_TRAFFIC=true
WINDOW_MIN=20
# Ingestion is not instant, so assertions are retried rather than failed on first miss.
POLL_ATTEMPTS=10
POLL_INTERVAL=20

while [ $# -gt 0 ]; do
  case "$1" in
    --no-traffic) GENERATE_TRAFFIC=false ;;
    --window)     WINDOW_MIN="${2:?}"; shift ;;
    --attempts)   POLL_ATTEMPTS="${2:?}"; shift ;;
    -h|--help)    sed -n '2,10p' "$0"; exit 0 ;;
    *)            die "unknown flag: $1 (try --help)" ;;
  esac
  shift
done

require_tools curl jq

PASS=0
FAIL=0
SKIP=0
FAILED_CHECKS=()

pass() { PASS=$((PASS + 1)); printf '  \033[1;32mPASS\033[0m %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); FAILED_CHECKS+=("$1"); printf '  \033[1;31mFAIL\033[0m %s\n' "$*"; }
skip() { SKIP=$((SKIP + 1)); printf '  \033[1;33mSKIP\033[0m %s\n' "$*"; }

# The DD_SERVICE values the chart assigns, read from the chart itself so this can never
# drift from what was deployed.
CHART="$REPO_ROOT/charts/datadog-sample-app"
DD_SERVICES=()
if [ -d "$CHART" ] && command -v helm >/dev/null 2>&1; then
  # A read loop rather than mapfile: macOS ships bash 3.2, which has neither mapfile
  # nor readarray.
  while IFS= read -r svc; do
    [ -n "$svc" ] && DD_SERVICES+=("$svc")
  done < <(helm show values "$CHART" 2>/dev/null | awk '/^[[:space:]]+ddService:/ {print $2}')
fi
if [ ${#DD_SERVICES[@]} -eq 0 ]; then
  warn "could not read ddService names from the chart; using the built-in defaults"
  DD_SERVICES=(datadog-sample-frontend datadog-sample-catalog datadog-sample-inventory
               datadog-sample-payment datadog-sample-shipping datadog-sample-ai)
fi

# ---------------------------------------------------------------------------
# Generate traffic so there is something recent to find
# ---------------------------------------------------------------------------

if $GENERATE_TRAFFIC; then
  log "Generating traffic through the chain"
  if kubectl get ns "$APP_NAMESPACE" >/dev/null 2>&1; then
    # helm test drives the chain from inside the cluster, so no ingress or port-forward
    # is needed and the traffic looks exactly like the real thing.
    if helm test "$APP_RELEASE" -n "$APP_NAMESPACE" --timeout 6m >/dev/null 2>&1; then
      ok "traffic generated via helm test"
    else
      warn "helm test failed; asserting against whatever data already exists"
    fi
  else
    warn "namespace $APP_NAMESPACE not found; skipping traffic generation"
  fi
fi

# ---------------------------------------------------------------------------
# Datadog
# ---------------------------------------------------------------------------

echo ""
log "Datadog ($DD_SITE)"

dd_api="https://api.${DD_SITE}"

# Retries a jq-count assertion until it returns a positive number or attempts run out.
# Prints nothing itself; callers report the outcome.
dd_spans_count() {
  local service="$1"
  curl -sS --max-time 30 -X POST "$dd_api/api/v2/spans/events/search" \
    -H "Accept: application/json" \
    -H "Content-Type: application/json" \
    -H "DD-API-KEY: $DD_API_KEY" \
    -H "DD-APPLICATION-KEY: $DD_APP_KEY" \
    -d "{\"data\":{\"type\":\"search_request\",\"attributes\":{\"filter\":{\"from\":\"now-${WINDOW_MIN}m\",\"to\":\"now\",\"query\":\"service:${service}\"},\"page\":{\"limit\":5},\"sort\":\"-timestamp\"}}}" \
    2>/dev/null | jq -r '(.data // []) | length' 2>/dev/null || echo 0
}

if [ "$VERIFY_DATADOG" != true ]; then
  # The Agent still ships to Datadog; only reading it back is switched off. Reported as a
  # skip so the summary can never imply Datadog was verified when it was not.
  skip "Datadog readback disabled (VERIFY_DATADOG=$VERIFY_DATADOG); groundcover assertions still apply"
elif ! $DEPLOY_DATADOG; then
  skip "Datadog not deployed (DD_API_KEY is empty)"
elif [ -z "$DD_APP_KEY" ]; then
  fail "Datadog spans/metrics: DD_APP_KEY is not set. Reading data back needs an application key in addition to the API key. Create one at Organization Settings -> Application Keys and add DD_APP_KEY to .env."
else
  # Verify credentials before asserting on data, so an auth problem does not get reported
  # as "no telemetry arrived".
  auth_code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 20 \
    "$dd_api/api/v1/validate" -H "DD-API-KEY: $DD_API_KEY" 2>/dev/null)"
  if [ "$auth_code" != "200" ]; then
    fail "Datadog API key rejected (HTTP $auth_code) at $dd_api. Check DD_API_KEY and that DD_SITE=$DD_SITE matches the org."
  else
    pass "Datadog API key accepted"

    log "  Waiting for spans from ${#DD_SERVICES[@]} services (up to $((POLL_ATTEMPTS * POLL_INTERVAL))s)"
    missing=("${DD_SERVICES[@]}")
    for attempt in $(seq 1 "$POLL_ATTEMPTS"); do
      still_missing=()
      for svc in "${missing[@]}"; do
        [ "$(dd_spans_count "$svc")" -gt 0 ] 2>/dev/null || still_missing+=("$svc")
      done
      missing=("${still_missing[@]+"${still_missing[@]}"}")
      [ ${#missing[@]} -eq 0 ] && break
      [ "$attempt" -lt "$POLL_ATTEMPTS" ] && sleep "$POLL_INTERVAL"
    done

    for svc in "${DD_SERVICES[@]}"; do
      case " ${missing[*]+"${missing[*]}"} " in
        *" $svc "*) fail "Datadog traces: no spans for service:$svc in the last ${WINDOW_MIN}m" ;;
        *)          pass "Datadog traces: spans found for service:$svc" ;;
      esac
    done

    # Metrics travel a different path from traces (DogStatsD on 8125 rather than APM on
    # 8126), so a separate assertion is needed to cover it.
    now="$(date +%s)"
    from=$((now - WINDOW_MIN * 60))
    metric_query="sum:datadog_sample_app.checkout.hops{*}.as_count()"
    series="$(curl -sS --max-time 30 -G "$dd_api/api/v1/query" \
      --data-urlencode "from=$from" --data-urlencode "to=$now" \
      --data-urlencode "query=$metric_query" \
      -H "DD-API-KEY: $DD_API_KEY" -H "DD-APPLICATION-KEY: $DD_APP_KEY" \
      2>/dev/null | jq -r '(.series // []) | length' 2>/dev/null || echo 0)"
    if [ "${series:-0}" -gt 0 ] 2>/dev/null; then
      pass "Datadog metrics: $metric_query returned $series series"
    else
      fail "Datadog metrics: $metric_query returned no data. DogStatsD (port 8125) may not be reaching the Agent; confirm datadog.dogstatsd.useHostPort is true."
    fi
  fi
fi

# ---------------------------------------------------------------------------
# groundcover
# ---------------------------------------------------------------------------

echo ""
log "groundcover ($GC_API_URL)"

# Instant PromQL query. groundcover's read API is Prometheus-compatible.
# ref: https://docs.groundcover.com/use-groundcover/remote-access-and-apis/api-examples/query-metrics
gc_promql() {
  local query="$1"
  local args=(-sS --max-time 30 -G "$GC_API_URL/api/prometheus/api/v1/query"
    --data-urlencode "query=$query"
    -H "Accept: application/json"
    -H "Authorization: Bearer $GC_API_KEY")
  [ -n "$GC_BACKEND_ID" ] && args+=(-H "X-Backend-Id: $GC_BACKEND_ID")
  curl "${args[@]}" 2>/dev/null
}

gc_result_count() {
  gc_promql "$1" | jq -r '(.data.result // []) | length' 2>/dev/null || echo 0
}

if ! $DEPLOY_GROUNDCOVER; then
  skip "groundcover not deployed (GC_INGESTION_KEY is empty)"
elif [ -z "$GC_API_KEY" ]; then
  fail "groundcover assertions: GC_API_KEY is not set. Ingestion keys only write data; reading it back needs an API key. Create one at Settings -> Access -> API Keys and add GC_API_KEY to .env."
else
  probe="$(gc_promql 'up')"
  if [ -z "$probe" ] || ! echo "$probe" | jq -e '.status' >/dev/null 2>&1; then
    fail "groundcover API unreachable or rejected the key at $GC_API_URL. Check GC_API_KEY, GC_API_URL, and GC_BACKEND_ID if the account has multiple backends."
  else
    pass "groundcover API key accepted"

    log "  Waiting for this cluster to report (up to $((POLL_ATTEMPTS * POLL_INTERVAL))s)"
    cluster_q="count(count by (__name__) ({cluster=\"$CLUSTER_NAME\"}))"
    found=0
    for attempt in $(seq 1 "$POLL_ATTEMPTS"); do
      [ "$(gc_result_count "$cluster_q")" -gt 0 ] 2>/dev/null && { found=1; break; }
      [ "$attempt" -lt "$POLL_ATTEMPTS" ] && sleep "$POLL_INTERVAL"
    done
    if [ "$found" -eq 1 ]; then
      pass "groundcover: cluster '$CLUSTER_NAME' is reporting metrics"
    else
      fail "groundcover: no metrics for cluster '$CLUSTER_NAME'. Confirm the sensor is running (kubectl get pods -n $GROUNDCOVER_NAMESPACE) and that CLUSTER_NAME matches clusterId."
    fi

    # The dual-shipped DogStatsD metrics. Datadog metric names are dot-separated and
    # Prometheus names are underscore-separated, and which form is stored depends on the
    # ingestion path, so accept either rather than guessing.
    # Every candidate is scoped to this cluster. Unscoped, they match any cluster shipping
    # to the same backend, so a shared or multi-tenant backend would report a pass on
    # somebody else's data, or on this cluster's own data from a previous run.
    dualship_found=""
    for candidate in \
      "datadog_sample_app_checkout_hops{cluster=\"$CLUSTER_NAME\"}" \
      "datadog_sample_app_checkout_hops_total{cluster=\"$CLUSTER_NAME\"}" \
      "{__name__=~\"datadog_sample_app.*\", cluster=\"$CLUSTER_NAME\"}"
    do
      if [ "$(gc_result_count "$candidate")" -gt 0 ] 2>/dev/null; then
        dualship_found="$candidate"
        break
      fi
    done
    if [ -n "$dualship_found" ]; then
      pass "groundcover: dual-shipped custom metrics present ($dualship_found)"
    else
      fail "groundcover: no dual-shipped custom metrics found. The Agent posts DogStatsD metrics to $GC_METRICS_ENDPOINT; confirm the sensor Service is reachable from the Agent (make verify) and that datadog.dogstatsd.useHostPort is true so the app can reach the Agent at all."
    fi

    # Datadog-forwarded APM metrics, which only exist if the trace stream arrived. Scoped to
    # this cluster for the same reason as above: unscoped, this passes on any cluster's
    # trace_* series and would claim dual shipping worked when nothing was forwarded at all.
    if [ "$(gc_result_count "{__name__=~\"trace_.*\", cluster=\"$CLUSTER_NAME\"}")" -gt 0 ] 2>/dev/null; then
      pass "groundcover: Datadog APM metrics present (trace_*)"
    else
      # Not fatal: APM metric forwarding depends on the Agent's trace pipeline and may
      # lag well behind the spans themselves.
      skip "groundcover: no trace_* APM metrics yet (these can lag; check Traces in the UI)"
    fi
  fi
fi

# ---------------------------------------------------------------------------
# In-cluster sanity, always useful when something above failed
# ---------------------------------------------------------------------------

echo ""
log "In-cluster"
if kubectl get ns "$APP_NAMESPACE" >/dev/null 2>&1; then
  not_ready="$(kubectl get pods -n "$APP_NAMESPACE" \
    -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.phase}{"\n"}{end}' 2>/dev/null \
    | awk '$2 != "Running" && $2 != "Succeeded" {print $1}')"
  if [ -z "$not_ready" ]; then
    pass "all app pods running in $APP_NAMESPACE"
  else
    fail "app pods not running: $(echo "$not_ready" | tr '\n' ' ')"
  fi
else
  skip "namespace $APP_NAMESPACE not found"
fi

# ---------------------------------------------------------------------------

echo ""
printf '\033[1m=== %d passed, %d failed, %d skipped ===\033[0m\n' "$PASS" "$FAIL" "$SKIP"
if [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "Failed checks:"
  for c in "${FAILED_CHECKS[@]}"; do printf '  - %s\n' "$c"; done
  exit 1
fi
if [ "$PASS" -eq 0 ]; then
  # Everything skipped. Reporting success here would be actively misleading, since
  # nothing was actually verified.
  warn "nothing was verified: no backend is configured and no cluster was reachable"
  warn "set DD_API_KEY/DD_APP_KEY and GC_INGESTION_KEY/GC_API_KEY in .env, then deploy"
  exit 1
fi
if [ "$SKIP" -gt 0 ]; then
  log "Telemetry confirmed in every backend that was checked ($SKIP skipped, see above)"
else
  log "Telemetry confirmed in every configured backend"
fi
