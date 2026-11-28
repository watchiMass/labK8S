#!/usr/bin/env bash
# Prepares the scenario for the "Batch workload placement" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t02

# Remove a taint left by a previous run before choosing the node again.
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  OLD_NODE=$(cat "$SCRIPT_DIR/node.txt")
  if [[ -n "$OLD_NODE" ]]; then
    kubectl taint node "$OLD_NODE" dedicated- >/dev/null 2>&1 || true
  fi
fi

info "Resetting namespace $NS..."
delete_namespaces "$NS"

NODE=$(first_worker)
if [[ -z "$NODE" ]]; then
  NODE=$(controlplane_node)
fi
[[ -n "$NODE" ]] || die "No node found to host this exercise."

CP_NODE=false
if [[ -n "$(kubectl get node "$NODE" -l node-role.kubernetes.io/control-plane \
  -o name 2>/dev/null || true)" ]]; then
  CP_NODE=true
fi

printf '%s\n' "$NODE" > "$SCRIPT_DIR/node.txt"
info "Selected node: $NODE"

info "Reserving $NODE for batch workloads..."
kubectl taint node "$NODE" dedicated=special:NoSchedule --overwrite >/dev/null \
  || die "Could not apply the taint to $NODE."

kubectl create namespace "$NS" >/dev/null

info "Creating Deployment batch-worker..."
{
  cat <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: batch-worker
  namespace: cka-t02
  labels:
    app: batch-worker
spec:
  replicas: 1
  selector:
    matchLabels:
      app: batch-worker
  template:
    metadata:
      labels:
        app: batch-worker
    spec:
YAML
  if [[ "$CP_NODE" == "true" ]]; then
    cat <<'YAML'
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
YAML
  fi
  cat <<YAML
      nodeSelector:
        kubernetes.io/hostname: $NODE
YAML
  cat <<'YAML'
      containers:
        - name: worker
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML
} | kubectl apply -f - >/dev/null

info "Waiting until the batch-worker Pod is Pending..."
pod_is_pending() {
  [[ "$(kubectl -n "$NS" get pods -l app=batch-worker \
    -o jsonpath='{.items[0].status.phase}' 2>/dev/null)" == "Pending" ]]
}
wait_until 90 pod_is_pending \
  || die "The batch-worker Pod did not become Pending."

info "Scenario ready. Reserved node: $NODE (recorded in node.txt)."
