#!/usr/bin/env bash
# Restores the environment after the "Proxy path" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n09

mode=$(kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.mode}' 2>/dev/null || true)
if [[ "$mode" != "iptables" ]]; then
  info "Restoring kube-proxy mode to iptables..."
  kubectl -n kube-system patch configmap kube-proxy --type merge \
    -p '{"data":{"mode":"iptables"}}' >/dev/null 2>&1 \
    || warn "Could not patch the kube-proxy ConfigMap."
  kubectl -n kube-system rollout restart daemonset/kube-proxy >/dev/null 2>&1 \
    || warn "Could not restart the kube-proxy DaemonSet."
  kubectl -n kube-system rollout status daemonset/kube-proxy --timeout=180s >/dev/null 2>&1 \
    || warn "kube-proxy did not fully roll out in iptables mode."
else
  info "kube-proxy already runs in iptables mode."
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"

rm -f "$SCRIPT_DIR/mode.txt"

info "Reset complete."
