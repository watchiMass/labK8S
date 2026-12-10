#!/usr/bin/env bash
# Restores the environment after the "Worker runtime recovery" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

NS=cka-a10
NODE_FILE="$SCRIPT_DIR/node.txt"
BACKUP_CONTAINERD="$SCRIPT_DIR/containerd-config.toml.orig"
BACKUP_KUBELET="$SCRIPT_DIR/kubelet-config.yaml.orig"
BACKUP_INSTANCE_CONFIG="$SCRIPT_DIR/instance-config.yaml.orig"
BACKUP_KUBEADM_FLAGS="$SCRIPT_DIR/kubeadm-flags.env.orig"

NODE=""
if [[ -s "$NODE_FILE" ]]; then
  NODE="$(head -n1 "$NODE_FILE")"
fi

if [[ -n "$NODE" ]] && kubectl get node "$NODE" --no-headers --show-labels 2>/dev/null \
  | grep -q 'node-role.kubernetes.io/control-plane'; then
  warn "node.txt names a control-plane node; refusing to restore runtime files on it."
  NODE=""
fi

node_ready() {
  [[ "$(kubectl get node "$NODE" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
}

restore_file() {
  local node="$1" dst="$2" src="$3"
  [[ -f "$src" ]] || return 0
  if ! ssh -o BatchMode=yes "$node" "sudo tee '$dst' >/dev/null" < "$src"; then
    warn "Could not restore $dst on $node."
  fi
}

restart_runtime() {
  local node="$1"
  if ! ssh -o BatchMode=yes "$node" "sudo systemctl restart containerd" >/dev/null 2>&1; then
    warn "containerd restart on $node returned a non-zero status."
  fi
  if ! ssh -o BatchMode=yes "$node" "sudo systemctl restart kubelet" >/dev/null 2>&1; then
    warn "kubelet restart on $node returned a non-zero status."
  fi
}

if [[ -z "$NODE" ]]; then
  warn "node.txt is missing; cannot locate the worker to restore."
else
  if ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" true >/dev/null 2>&1; then
    if [[ -f "$BACKUP_CONTAINERD" || -f "$BACKUP_KUBELET" ]]; then
      info "Restoring the runtime configuration on $NODE..."
      restore_file "$NODE" /var/lib/kubelet/config.yaml "$BACKUP_KUBELET"
      restore_file "$NODE" /var/lib/kubelet/instance-config.yaml "$BACKUP_INSTANCE_CONFIG"
      restore_file "$NODE" /var/lib/kubelet/kubeadm-flags.env "$BACKUP_KUBEADM_FLAGS"
      restore_file "$NODE" /etc/containerd/config.toml "$BACKUP_CONTAINERD"
      restart_runtime "$NODE"
      if kubectl get node "$NODE" >/dev/null 2>&1; then
        info "Waiting up to 180s for $NODE to become Ready..."
        wait_until 180 node_ready \
          || warn "Node $NODE is still NotReady; check kubelet and containerd manually."
      else
        warn "Node $NODE is not registered in the cluster; skipping the Ready wait."
      fi
    else
      warn "No configuration backups found for $NODE; nothing to restore."
    fi
  else
    warn "Cannot SSH to $NODE; skipping the runtime restore."
  fi
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"

rm -f "$BACKUP_CONTAINERD" "$BACKUP_KUBELET" "$BACKUP_INSTANCE_CONFIG" "$BACKUP_KUBEADM_FLAGS" "$NODE_FILE"

info "Reset complete."
