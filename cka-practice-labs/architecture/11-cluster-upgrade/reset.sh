#!/usr/bin/env bash
# Restores the environment after the "Cluster upgrade" exercise.
# The cluster is deliberately NOT downgraded.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

if command -v kubectl >/dev/null 2>&1 \
  && kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1; then
  info "Uncordoning all nodes..."
  while IFS= read -r node; do
    [[ -n "$node" ]] || continue
    kubectl uncordon "$node" >/dev/null 2>&1 || true
  done < <(kubectl get nodes \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null || true)
else
  warn "The Kubernetes API is not reachable; skipping uncordon."
fi

rm -f "$SCRIPT_DIR/before.txt"
info "before.txt removed."

info "This reset does NOT downgrade the cluster: the nodes keep their current version."
info "The Vagrant lab is disposable; rebuild it to return to v1.36.x."
info "Reset complete."
