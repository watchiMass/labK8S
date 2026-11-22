#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

QWORK="$SCRIPT_DIR"
if kubectl cluster-info >/dev/null 2>&1; then
  WORKER=$(cat "$QWORK/node.txt" 2>/dev/null || true)
  if [[ -f "$QWORK/taint-added" && -n "$WORKER" ]]; then
    kubectl taint node "$WORKER" dedicated=cka:NoSchedule- >/dev/null 2>&1 || true
  fi
  if [[ -f "$QWORK/label-added" && -n "$WORKER" ]]; then
    label=$(kubectl get node "$WORKER" -o jsonpath='{.metadata.labels.dedicated}' 2>/dev/null || true)
    if [[ "$label" == "cka" ]]; then
      kubectl label node "$WORKER" dedicated- >/dev/null
    fi
  fi
  kubectl delete namespace b12-pending --ignore-not-found >/dev/null 2>&1 || true
fi
rm -f "$QWORK/node.txt" "$QWORK/taint-added" "$QWORK/label-added"
info "Cleaned up the namespace and node state this question added."
