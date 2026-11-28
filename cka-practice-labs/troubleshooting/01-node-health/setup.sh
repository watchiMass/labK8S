#!/usr/bin/env bash
# Prepares the scenario for the "Worker node recovery" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t01

info "Resetting namespace $NS..."
delete_namespaces "$NS"

rm -f "$SCRIPT_DIR/node.txt"

NODE=$(record_worker "$SCRIPT_DIR/node.txt") \
  || die "No worker node found; this exercise needs the 3-node Vagrant lab."
info "Selected worker: $NODE"

info "Checking SSH access to $NODE..."
ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" true \
  || die "Cannot SSH to $NODE. Run this exercise from the kubeadm control-plane node with worker SSH access."

kubectl create namespace "$NS" >/dev/null

info "Stopping and disabling kubelet on $NODE..."
ssh -o BatchMode=yes "$NODE" "sudo systemctl disable --now kubelet" \
  || die "Could not stop kubelet on $NODE."

info "Waiting up to 120s for $NODE to report NotReady..."
node_not_ready() {
  [[ "$(kubectl get node "$NODE" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" != "True" ]]
}
wait_until 120 node_not_ready \
  || die "Node $NODE did not become NotReady within 120s."

info "Creating Pod probe pinned to $NODE..."
cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: v1
kind: Pod
metadata:
  name: probe
  namespace: cka-t01
  labels:
    app: probe
spec:
  nodeSelector:
    kubernetes.io/hostname: $NODE
  containers:
    - name: probe
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

pod_is_pending() {
  [[ "$(pod_phase "$NS" probe)" == "Pending" ]]
}
wait_until 60 pod_is_pending \
  || warn "Pod probe is not Pending yet; it should stay Pending while $NODE is NotReady."

info "Scenario ready. Affected worker: $NODE (recorded in node.txt)."
