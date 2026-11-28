#!/usr/bin/env bash
# Restores the environment after the "Worker node maintenance" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a03

NODE=""
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  NODE=$(cat "$SCRIPT_DIR/node.txt")
fi

if [[ -n "$NODE" ]]; then
  info "Uncordoning worker $NODE..."
  kubectl uncordon "$NODE" >/dev/null 2>&1 \
    || warn "Could not uncordon $NODE (the Node may no longer exist)."
else
  warn "node.txt not found; skipping uncordon."
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"

rm -f "$SCRIPT_DIR/node.txt"

info "Reset complete."
