#!/usr/bin/env bash
# Restores the environment after the "Custom resource and operator" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a09
CRD=widgets.example.com
OPERATOR_DIR="$SCRIPT_DIR/operator"

crd_gone() {
  ! kubectl get crd "$CRD" >/dev/null 2>&1
}

info "Deleting CRD $CRD (cluster-scoped)..."
kubectl delete crd "$CRD" --ignore-not-found --timeout=120s >/dev/null 2>&1 || true
wait_until 120 crd_gone || warn "CRD $CRD is still terminating."

delete_namespaces "$NS"
rm -rf "$OPERATOR_DIR"

info "Reset complete."
