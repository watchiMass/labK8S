#!/usr/bin/env bash
# Restores the environment after the "Volume binding" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t11
PV=data-pv
DATA_DIR=/mnt/cka-t11
NODE_FILE="$SCRIPT_DIR/node.txt"

is_local_node() {
  local node="$1"
  [[ "$node" == "$(hostname)" || "$node" == "$(hostname -s 2>/dev/null || true)" ]]
}

NODE=""
if [[ -f "$NODE_FILE" ]]; then
  NODE=$(cat "$NODE_FILE")
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"

info "Deleting PersistentVolume $PV..."
kubectl delete pv "$PV" --ignore-not-found --wait=true --timeout=120s >/dev/null 2>&1 || true

if [[ -n "$NODE" ]]; then
  need_root_or_sudo
  info "Removing $DATA_DIR on $NODE..."
  if is_local_node "$NODE"; then
    $SUDO rm -rf "$DATA_DIR" || true
  else
    ssh "$NODE" "sudo rm -rf '$DATA_DIR'" || true
  fi
else
  warn "node.txt not found; skipping removal of $DATA_DIR."
fi

rm -f "$NODE_FILE"
info "Reset complete."
