#!/usr/bin/env bash
# Validates the "Control-plane outage" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_cmd kubectl

NS=cka-t07

info "Waiting for the Kubernetes API to answer /readyz (up to 180 s)..."
api_ok=0
for _ in $(seq 1 90); do
  if kubectl get --raw=/readyz >/dev/null 2>&1; then
    api_ok=1
    break
  fi
  sleep 2
done

if [[ "$api_ok" -eq 1 ]]; then
  pass "The Kubernetes API answers /readyz"
else
  fail "The Kubernetes API answers /readyz" "API reachable (/readyz returns ok)" "unreachable after 180 s"
fi

pod_ready_label() {
  local label="$1"
  [[ "$(kubectl -n kube-system get pods -l "$label" \
    -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
}
for _ in 1 2 3 4 5; do
  if pod_ready_label component=kube-apiserver && pod_ready_label component=etcd; then
    break
  fi
  sleep 4
done

apiserver_ready=$(kubectl -n kube-system get pods -l component=kube-apiserver \
  -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "kube-apiserver static Pod is Ready" "$apiserver_ready" "True"

etcd_ready=$(kubectl -n kube-system get pods -l component=etcd \
  -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "etcd static Pod is Ready" "$etcd_ready" "True"

state=$(kubectl -n "$NS" get configmap baseline \
  -o jsonpath='{.data.state}' 2>/dev/null || true)
check_eq "ConfigMap baseline still holds state=before-outage" "$state" "before-outage"

info "Waiting for Deployment probe to be ready (up to 120 s)..."
if wait_deployment "$NS" probe 120; then
  ready=$(kubectl -n "$NS" get deployment probe \
    -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
  check_eq "Deployment probe has 1 ready replica" "$ready" "1"
else
  fail "Deployment probe becomes 1/1 Ready" "readyReplicas=1" "not ready within 120 s"
fi

summary
