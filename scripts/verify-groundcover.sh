#!/usr/bin/env bash
# In-cluster health check for the groundcover sensor and the Datadog Agent's path to it.
#
#   ./scripts/verify-groundcover.sh
#
# This checks plumbing only. To prove data actually landed in a backend, run `make e2e`.
# Exits non-zero if any check fails, so it is usable as a gate in CI.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/load-env.sh
source "$REPO_ROOT/scripts/load-env.sh"

require_tools kubectl

PASS=0
FAIL=0
pass() { PASS=$((PASS + 1)); printf '  \033[1;32mPASS\033[0m %s\n' "$*"; }
failed() { FAIL=$((FAIL + 1)); printf '  \033[1;31mFAIL\033[0m %s\n' "$*"; }

SENSOR_SVC="${GROUNDCOVER_RELEASE}-sensor"

log "1. groundcover namespace"
if kubectl get ns "$GROUNDCOVER_NAMESPACE" >/dev/null 2>&1; then
  pass "namespace $GROUNDCOVER_NAMESPACE exists"
else
  failed "namespace $GROUNDCOVER_NAMESPACE not found. Install the sensor: set GC_INGESTION_KEY in .env then run make demo-up"
  printf '\n\033[1m=== %d passed, %d failed ===\033[0m\n' "$PASS" "$FAIL"
  exit 1
fi

log "2. sensor pods ready"
# Counts containers reported ready rather than just pod phase: a sensor stuck in
# CrashLoopBackOff can still report Running briefly.
total=0
ready=0
while read -r name status; do
  [ -z "$name" ] && continue
  total=$((total + 1))
  [ "$status" = "true" ] && ready=$((ready + 1))
done < <(kubectl get pods -n "$GROUNDCOVER_NAMESPACE" \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.containerStatuses[0].ready}{"\n"}{end}' 2>/dev/null)

if [ "$total" -eq 0 ]; then
  failed "no pods in $GROUNDCOVER_NAMESPACE"
elif [ "$ready" -eq "$total" ]; then
  pass "$ready/$total pods ready"
else
  failed "only $ready/$total pods ready. Inspect: kubectl get pods -n $GROUNDCOVER_NAMESPACE"
fi

log "3. sensor Service exists"
if kubectl get svc "$SENSOR_SVC" -n "$GROUNDCOVER_NAMESPACE" >/dev/null 2>&1; then
  # The Agent dual-ships to port 8126 on this Service; if the port is absent the Agent's
  # posts fail even though the Service resolves.
  if kubectl get svc "$SENSOR_SVC" -n "$GROUNDCOVER_NAMESPACE" \
      -o jsonpath='{.spec.ports[*].port}' 2>/dev/null | tr ' ' '\n' | grep -qx 8126; then
    pass "$SENSOR_SVC exposes 8126"
  else
    failed "$SENSOR_SVC exists but does not expose 8126, which the Agent dual-ships to"
  fi
else
  failed "Service $SENSOR_SVC not found. The Agent's dual-ship endpoints are derived from the release name '$GROUNDCOVER_RELEASE'; if the release was renamed, the endpoints no longer resolve."
fi

log "4. sensor endpoints have backing pods"
eps="$(kubectl get endpoints "$SENSOR_SVC" -n "$GROUNDCOVER_NAMESPACE" \
  -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null)"
if [ -n "$eps" ]; then
  pass "$(echo "$eps" | wc -w | tr -d ' ') endpoint address(es)"
else
  failed "$SENSOR_SVC has no ready endpoints, so the Agent has nowhere to send data"
fi

log "5. Datadog Agent to sensor connectivity"
if ! kubectl get ns "$DATADOG_NAMESPACE" >/dev/null 2>&1; then
  printf '  \033[1;33mSKIP\033[0m namespace %s not found; nothing dual-ships yet\n' "$DATADOG_NAMESPACE"
else
  # Run the probe from the datadog namespace so it exercises the same network path and
  # any NetworkPolicy the Agent would hit. A 404 from the sensor root is a success here:
  # it proves TCP connect plus an HTTP response, which is all that matters.
  probe_url="$GC_SENSOR_ENDPOINT/"
  code="$(kubectl run gc-conn-probe-$$ --rm -i --restart=Never \
    -n "$DATADOG_NAMESPACE" --image=curlimages/curl:8.10.1 --quiet \
    --overrides='{"spec":{"terminationGracePeriodSeconds":0}}' \
    -- curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$probe_url" 2>/dev/null | tr -d '\r\n')"
  if [ -n "$code" ] && [ "$code" != "000" ]; then
    pass "reached $probe_url from $DATADOG_NAMESPACE (HTTP $code)"
  else
    failed "cannot reach $probe_url from the $DATADOG_NAMESPACE namespace. Check NetworkPolicies and that the sensor is ready."
  fi
fi

log "6. Agent forwarder errors"
if kubectl get ns "$DATADOG_NAMESPACE" >/dev/null 2>&1; then
  agent_pod="$(kubectl get pods -n "$DATADOG_NAMESPACE" \
    -l app.kubernetes.io/component=agent -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
  [ -z "$agent_pod" ] && agent_pod="$(kubectl get pods -n "$DATADOG_NAMESPACE" \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)"
  if [ -n "$agent_pod" ]; then
    # The dual-ship endpoints carry the literal groundcover-nokeyneeded placeholder, so a
    # 403 here is not a groundcover key problem. It is either the Agent having started
    # before the sensor Service existed, or the real Datadog key being rejected.
    forbidden="$(kubectl logs -n "$DATADOG_NAMESPACE" "$agent_pod" --all-containers \
      --tail=500 2>/dev/null | grep -ci '403\|API Key invalid' || true)"
    if [ "${forbidden:-0}" -gt 0 ]; then
      # These 403s are always about the Datadog intake, never the sensor, because the
      # dual-ship endpoints carry a placeholder instead of a credential. So when Datadog
      # readback is switched off, a rejected Datadog key is an accepted condition rather
      # than a groundcover fault, and failing here would report the sensor as broken.
      if [ "$VERIFY_DATADOG" != true ]; then
        printf '  \033[1;33mSKIP\033[0m %s Agent log line(s) mention 403 or invalid key. Expected with VERIFY_DATADOG=%s, and it does not affect shipping to the sensor.\n' \
          "$forbidden" "$VERIFY_DATADOG"
      else
        failed "$forbidden log line(s) mention 403 or 'API Key invalid'. Check DD_API_KEY and DD_SITE; if the sensor was installed after the Agent, re-run the installer to fix the ordering."
      fi
    else
      pass "no 403 or invalid-key errors in the last 500 Agent log lines"
    fi
  else
    printf '  \033[1;33mSKIP\033[0m no Agent pod found\n'
  fi
else
  printf '  \033[1;33mSKIP\033[0m namespace %s not found\n' "$DATADOG_NAMESPACE"
fi

echo ""
printf '\033[1m=== %d passed, %d failed ===\033[0m\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "The sensor plumbing is not healthy. Useful next steps:"
  printf '  kubectl get pods -n %s\n' "$GROUNDCOVER_NAMESPACE"
  printf '  kubectl logs -n %s -l app.kubernetes.io/name=sensor --tail=50\n' "$GROUNDCOVER_NAMESPACE"
  exit 1
fi
log "Sensor plumbing healthy. Run 'make e2e' to prove data reached the backends."
