#!/usr/bin/env bash
# Validates the "Volume binding" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t11
PV=data-pv
NODE=$(cat "$SCRIPT_DIR/node.txt" 2>/dev/null || true)

info "Validating PV $PV, PVC data, Deployment writer and the data file..."

if [[ -n "$NODE" ]]; then
  pass "Target node recorded in node.txt: $NODE"
else
  fail "node.txt present and non-empty" "resource exists / setup.sh has been run" "not found or empty"
fi

pvc_phase=$(kubectl -n "$NS" get pvc data -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "PVC data is Bound" "$pvc_phase" "Bound"

pv_phase=$(kubectl get pv "$PV" -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "PV $PV is Bound" "$pv_phase" "Bound"

pv_capacity=$(kubectl get pv "$PV" -o jsonpath='{.spec.capacity.storage}' 2>/dev/null || true)
check_eq "PV $PV keeps its 1Gi capacity" "$pv_capacity" "1Gi"

claim_name=$(kubectl get pv "$PV" -o jsonpath='{.spec.claimRef.name}' 2>/dev/null || true)
check_eq "PV $PV is bound to PVC data" "$claim_name" "data"

claim_ns=$(kubectl get pv "$PV" -o jsonpath='{.spec.claimRef.namespace}' 2>/dev/null || true)
check_eq "PV $PV is bound in namespace $NS" "$claim_ns" "$NS"

info "Waiting for Deployment writer to become ready (up to 120 s)..."
if wait_deployment "$NS" writer 120; then
  pass "Deployment writer rollout completed"
else
  fail "Deployment writer becomes Ready" "readyReplicas=1" "not ready within 120 s"
fi

ready=$(kubectl -n "$NS" get deployment writer -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment writer has 1 ready replica" "$ready" "1"

pod_name=$(kubectl -n "$NS" get pods -l app=writer \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.phase}{"\n"}{end}' 2>/dev/null \
  | awk '$2 == "Running" {print $1; exit}')
if [[ -z "$pod_name" ]]; then
  pod_name=$(kubectl -n "$NS" get pods -l app=writer \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
fi

pod_node=$(kubectl -n "$NS" get pod "$pod_name" \
  -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
if [[ -n "$NODE" ]]; then
  check_eq "writer Pod runs on the target node $NODE" "$pod_node" "$NODE"
fi

content=""
if [[ -n "$pod_name" ]]; then
  content=$(kubectl -n "$NS" exec "$pod_name" -- cat /data/ready 2>/dev/null \
    | tr -d '\r\n' || true)
fi
check_eq "File /data/ready contains 'ready'" "$content" "ready"

summary
