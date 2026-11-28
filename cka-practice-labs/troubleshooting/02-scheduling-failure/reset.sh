#!/usr/bin/env bash
# Restores the environment after the "Batch workload placement" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t02

NODE=""
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  NODE=$(cat "$SCRIPT_DIR/node.txt")
fi

if [[ -n "$NODE" ]]; then
  info "Removing the dedicated taint from $NODE..."
  kubectl taint node "$NODE" dedicated- >/dev/null 2>&1 || true
else
  warn "node.txt not found; looking for a leftover dedicated taint on all nodes..."
  for node in $(kubectl get nodes \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null); do
    kubectl taint node "$node" dedicated- >/dev/null 2>&1 || true
  done
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"

rm -f "$SCRIPT_DIR/node.txt"

info "Reset complete."
