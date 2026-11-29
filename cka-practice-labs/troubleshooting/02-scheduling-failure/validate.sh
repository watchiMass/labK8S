#!/usr/bin/env bash
# Validates the "Batch workload placement" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t02

NODE=""
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  NODE=$(cat "$SCRIPT_DIR/node.txt")
fi
if [[ -z "$NODE" ]]; then
  fail "node.txt exists" "resource exists / setup.sh has been run" "not found"
  summary
fi

info "Validating the reservation on $NODE and the batch-worker Deployment..."

taints=$(kubectl get node "$NODE" \
  -o jsonpath='{range .spec.taints[*]}{.key}={.value}:{.effect}{"\n"}{end}' 2>/dev/null || true)
check_contains "Taint dedicated=special:NoSchedule is still present on $NODE" \
  "$taints" "dedicated=special:NoSchedule"

replicas=$(kubectl -n "$NS" get deployment batch-worker \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment batch-worker has 1 replica" "$replicas" "1"

ready=$(kubectl -n "$NS" get deployment batch-worker \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment batch-worker has 1 ready replica" "$ready" "1"

pod=$(kubectl -n "$NS" get pods -l app=batch-worker \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
if [[ -z "$pod" ]]; then
  fail "Pod for Deployment batch-worker exists" "a Pod matching label app=batch-worker" "not found"
else
  phase=$(pod_phase "$NS" "$pod")
  check_eq "Pod $pod is Running" "$phase" "Running"

  pod_node=$(kubectl -n "$NS" get pod "$pod" \
    -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
  check_eq "Pod $pod is scheduled on $NODE" "$pod_node" "$NODE"
fi

summary
