#!/usr/bin/env bash
# Validates the "Orders API restart loop" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t03

info "Validating ConfigMap orders-config and Deployment orders-api..."

cm_value=$(kubectl -n "$NS" get configmap orders-config \
  -o go-template='{{index .data "application.conf"}}' 2>/dev/null || true)
check_eq "ConfigMap orders-config still has application.conf=mode=production" \
  "$cm_value" "mode=production"

replicas=$(kubectl -n "$NS" get deployment orders-api \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment orders-api keeps 1 replica" "$replicas" "1"

if wait_deployment "$NS" orders-api 90; then
  # A container without a readiness probe is briefly Ready at every restart.
  # Re-check after a settle period so a CrashLoopBackOff cannot pass.
  sleep 6
  sustained_ready=$(kubectl -n "$NS" get deployment orders-api \
    -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
  if [[ "$sustained_ready" == "1" ]]; then
    pass "Deployment orders-api is 1/1 Ready"
  else
    fail "Deployment orders-api stays 1/1 Ready" "readyReplicas=1 after the settle period" "${sustained_ready:-0}"
  fi
else
  fail "Deployment orders-api becomes 1/1 Ready" "readyReplicas=1" "not ready within 90 s"
fi

pod=$(kubectl -n "$NS" get pods -l app=orders-api \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
if [[ -z "$pod" ]]; then
  fail "Pod for Deployment orders-api exists" "a Pod matching label app=orders-api" "not found"
else
  if pod_ready "$NS" "$pod"; then
    pass "Pod $pod is Ready"
  else
    fail "Pod $pod is Ready" "Ready condition True" "not Ready"
  fi

  logs=$(kubectl -n "$NS" logs "$pod" --tail=100 2>/dev/null || true)
  check_contains "Logs of Pod $pod contain 'orders-api started'" \
    "$logs" "orders-api started"
fi

crashloop_pods() {
  kubectl -n "$NS" get pods \
    -o jsonpath='{range .items[*]}{.metadata.name}{" "}{range .status.containerStatuses[*]}{.state.waiting.reason}{" "}{end}{"\n"}{end}' 2>/dev/null \
    | awk '/CrashLoopBackOff/ {print $1}'
}
no_crashloop() { [[ -z "$(crashloop_pods)" ]]; }
wait_until 30 no_crashloop || true
if [[ -n "$pod" ]]; then
  check_eq "No Pod is in CrashLoopBackOff" "$(crashloop_pods)" ""
else
  fail "No Pod is in CrashLoopBackOff" "a Pod exists to inspect" "not found"
fi

summary
