#!/usr/bin/env bash
# Restores the environment after the "CNI recovery" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n12

CILIUM_BIN="${CILIUM_BIN:-$(command -v cilium 2>/dev/null || true)}"
if [[ -z "$CILIUM_BIN" && -x /usr/local/bin/cilium ]]; then
  CILIUM_BIN=/usr/local/bin/cilium
fi

patch_cilium_tolerations() {
  local ds
  for ds in cilium cilium-envoy; do
    kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1 || continue
    kubectl -n kube-system patch daemonset "$ds" --type=merge \
      -p '{"spec":{"template":{"spec":{"tolerations":[{"operator":"Exists"}]}}}}' \
      >/dev/null 2>&1 || true
  done
}

if kubectl -n kube-system get daemonset cilium >/dev/null 2>&1; then
  info "Cilium is installed; no reinstall needed."
else
  info "Cilium DaemonSet is missing; restoring it..."
  if [[ -n "$CILIUM_BIN" ]]; then
    if ! "$CILIUM_BIN" install --set ipam.mode=kubernetes >/dev/null 2>&1; then
      "$CILIUM_BIN" upgrade --set ipam.mode=kubernetes >/dev/null 2>&1 \
        || warn "cilium install/upgrade failed; reinstall Cilium manually."
    fi
    patch_cilium_tolerations
    kubectl -n kube-system rollout status daemonset/cilium --timeout=300s \
      >/dev/null 2>&1 \
      || warn "The Cilium DaemonSet is not ready yet; check it manually."
  else
    warn "Cilium CLI not found; cannot reinstall Cilium automatically."
  fi
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"
info "Reset complete."
