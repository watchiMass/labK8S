#!/usr/bin/env bash
# Prepares the scenario for the "Rejoin a worker node" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_kubectl
need_cmd ssh "SSH access from the control-plane node is required for this exercise."

NS=cka-a05
NODE_FILE="$SCRIPT_DIR/node.txt"

node_exists() {
  kubectl get node "$1" >/dev/null 2>&1
}

node_is_control_plane() {
  kubectl get node "$1" --no-headers --show-labels 2>/dev/null \
    | grep -q 'node-role.kubernetes.io/control-plane'
}

ssh_ok() {
  ssh -o BatchMode=yes -o ConnectTimeout=5 "$1" true >/dev/null 2>&1
}

# Re-runnable: remove the namespace before recreating the scenario.
delete_namespaces "$NS"

# Discover the worker dynamically. Keep a previously recorded target only when
# it is still a real worker of this cluster or is reachable over SSH.
NODE=""
if [[ -s "$NODE_FILE" ]]; then
  NODE="$(head -n1 "$NODE_FILE")"
fi

if [[ -n "$NODE" ]]; then
  if node_is_control_plane "$NODE"; then
    warn "$NODE is a control-plane node; a worker will be selected instead."
    NODE=""
  elif ! node_exists "$NODE" && ! ssh_ok "$NODE"; then
    warn "$NODE is neither registered nor reachable; a worker will be selected instead."
    NODE=""
  fi
fi

if [[ -z "$NODE" ]]; then
  NODE="$(record_worker "$NODE_FILE")"
fi

info "Selected worker: $NODE"

if node_exists "$NODE"; then
  info "Draining node $NODE..."
  kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data --force --timeout=180s >/dev/null \
    || die "Could not drain node $NODE."
fi

if ssh_ok "$NODE"; then
  info "Removing the kubeadm state on $NODE..."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo kubeadm reset -f" >/dev/null 2>&1 \
    || die "kubeadm reset failed on $NODE."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo systemctl stop kubelet" >/dev/null 2>&1 || true
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo rm -rf /etc/cni/net.d/*" >/dev/null 2>&1 || true
else
  if node_exists "$NODE"; then
    die "Cannot SSH to $NODE while it is still registered in the cluster."
  fi
  warn "Cannot SSH to $NODE; the node is already absent from the cluster."
fi

if node_exists "$NODE"; then
  info "Deleting the Node object for $NODE..."
  kubectl delete node "$NODE" >/dev/null || die "Could not delete the Node object for $NODE."
fi

node_absent() { ! node_exists "$NODE"; }
wait_until 60 node_absent || warn "The Node object for $NODE is still present."

info "Creating namespace $NS and the node-agent DaemonSet..."
kubectl create namespace "$NS" >/dev/null
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-agent
  namespace: cka-a05
  labels:
    app: node-agent
spec:
  selector:
    matchLabels:
      app: node-agent
  template:
    metadata:
      labels:
        app: node-agent
    spec:
      containers:
        - name: node-agent
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the node-agent DaemonSet on the remaining nodes..."
kubectl -n "$NS" rollout status daemonset/node-agent --timeout=180s >/dev/null \
  || die "DaemonSet node-agent did not become ready."

info "Scenario ready. Worker $NODE has been removed from the cluster."
info "The target node name is recorded in $NODE_FILE."
