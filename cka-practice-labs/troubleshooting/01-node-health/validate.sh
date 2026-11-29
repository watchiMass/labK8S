#!/usr/bin/env bash
# Validates the "Worker node recovery" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t01

NODE=""
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  NODE=$(cat "$SCRIPT_DIR/node.txt")
fi
if [[ -z "$NODE" ]]; then
  fail "node.txt exists" "resource exists / setup.sh has been run" "not found"
  summary
fi

info "Validating kubelet and node state on $NODE..."

active=$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
  "systemctl is-active kubelet" 2>/dev/null || true)
check_eq "kubelet is active on $NODE" "$active" "active"

enabled=$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
  "systemctl is-enabled kubelet" 2>/dev/null || true)
check_eq "kubelet is enabled at boot on $NODE" "$enabled" "enabled"

# The node needs a moment to drop its not-ready taint, then the Pod must be
# scheduled; allow a bounded grace period instead of requiring it instantly.
node_ready() {
  [[ "$(kubectl get node "$NODE" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
}
if [[ "$active" == "active" ]]; then
  wait_until 120 node_ready || true
fi

ready=$(kubectl get node "$NODE" \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "Node $NODE reports Ready=True" "$ready" "True"

pod_running() { [[ "$(pod_phase "$NS" probe)" == "Running" ]]; }
if [[ "$ready" == "True" ]]; then
  wait_until 90 pod_running || true
fi

phase=$(pod_phase "$NS" probe)
check_eq "Pod probe is Running" "$phase" "Running"

pod_node=$(kubectl -n "$NS" get pod probe \
  -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
check_eq "Pod probe runs on $NODE" "$pod_node" "$NODE"

summary
