#!/usr/bin/env bash
# Restores the environment after the "Worker node recovery" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t01

NODE=""
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  NODE=$(cat "$SCRIPT_DIR/node.txt")
fi

if [[ -n "$NODE" ]]; then
  info "Re-enabling kubelet on $NODE..."
  if ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
    "sudo systemctl enable --now kubelet"; then
    info "Waiting up to 180s for $NODE to become Ready..."
    node_is_ready() {
      [[ "$(kubectl get node "$NODE" \
        -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
    }
    wait_until 180 node_is_ready \
      || warn "Node $NODE is still NotReady; check kubelet manually."
  else
    warn "Could not re-enable kubelet on $NODE (is the host reachable?)."
  fi
else
  warn "node.txt not found; skipping kubelet restore."
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"

rm -f "$SCRIPT_DIR/node.txt"

info "Reset complete."
