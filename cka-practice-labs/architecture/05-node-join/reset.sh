#!/usr/bin/env bash
# Restores the environment after the "Rejoin a worker node" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_kubectl
need_root_or_sudo
need_cmd ssh "SSH access from the control-plane node is required for this exercise."

NS=cka-a05
NODE_FILE="$SCRIPT_DIR/node.txt"

node_exists() {
  kubectl get node "$1" >/dev/null 2>&1
}

node_ready() {
  [[ "$(kubectl get node "$NODE" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
}

ssh_ok() {
  ssh -o BatchMode=yes -o ConnectTimeout=5 "$NODE" true >/dev/null 2>&1
}

kubelet_configured() {
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
    "sudo test -f /etc/kubernetes/kubelet.conf" >/dev/null 2>&1
}

join_node() {
  local join_command

  ssh_ok || die "Cannot SSH to $NODE; cannot rejoin it."

  if node_exists "$NODE"; then
    info "Deleting the stale Node object for $NODE..."
    kubectl delete node "$NODE" >/dev/null 2>&1 || true
  fi

  info "Cleaning the kubeadm state on $NODE..."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo kubeadm reset -f" >/dev/null 2>&1 \
    || die "kubeadm reset failed on $NODE."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo systemctl stop kubelet" >/dev/null 2>&1 || true
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo rm -rf /etc/cni/net.d/*" >/dev/null 2>&1 || true

  info "Generating a fresh join command on the control plane..."
  join_command="$($SUDO kubeadm token create --print-join-command 2>/dev/null)" \
    || die "Could not generate a kubeadm join command."
  case "$join_command" in
    kubeadm\ join*) ;;
    *) die "Unexpected join command generated: $join_command" ;;
  esac

  info "Joining $NODE..."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo $join_command" >/dev/null 2>&1 \
    || die "kubeadm join failed on $NODE."

  info "Waiting up to 300 s for $NODE to become Ready..."
  wait_until 300 node_ready \
    || die "Node $NODE joined but did not become Ready within 300 s."
}

if [[ ! -s "$NODE_FILE" ]]; then
  warn "No node.txt found; there is no worker to rejoin."
  delete_namespaces "$NS"
  info "Reset complete."
  exit 0
fi

NODE="$(head -n1 "$NODE_FILE")"
if [[ -z "$NODE" ]]; then
  warn "node.txt is empty; there is no worker to rejoin."
  delete_namespaces "$NS"
  info "Reset complete."
  exit 0
fi

info "Ensuring worker $NODE is part of the cluster..."

if node_exists "$NODE"; then
  if node_ready; then
    info "Node $NODE is already registered and Ready."
  else
    info "Node $NODE is registered but not Ready."
    if kubelet_configured; then
      info "Starting kubelet on $NODE..."
      ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo systemctl start kubelet" >/dev/null 2>&1 || true
      if ! wait_until 300 node_ready; then
        warn "Node $NODE did not recover; reinitialising it."
        join_node
      fi
    else
      info "The kubelet identity is missing on $NODE; rejoining it."
      join_node
    fi
  fi
else
  join_node
fi

kubectl uncordon "$NODE" >/dev/null 2>&1 || true

delete_namespaces "$NS"
rm -f "$NODE_FILE"

info "Reset complete. Node $NODE is registered and Ready."
