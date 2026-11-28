#!/usr/bin/env bash
# Prepares the scenario for the "Control-plane certificate renewal" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_cmd kubeadm
need_kubectl
need_root_or_sudo

info "Ensuring the control plane is healthy before the exercise..."
kubectl get --raw=/readyz >/dev/null 2>&1 \
  || die "The Kubernetes API is not ready; cannot start this exercise."

api_pod_ready() {
  kubectl -n kube-system get pods -l component=kube-apiserver \
    -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
    | grep -qx 'True'
}
wait_until 60 api_pod_ready \
  || die "The kube-apiserver static Pod is not Ready."

# Keep the pre-exercise expiration data for reference; it is never printed.
info "Recording the current certificate expirations (not displayed)..."
$SUDO kubeadm certs check-expiration > "$SCRIPT_DIR/before.txt" 2>/dev/null \
  || warn "Could not record the current certificate expirations."

# A previous attempt may have produced this file; require a fresh run.
rm -f "$SCRIPT_DIR/cert-expiration.txt"

info "Scenario ready. The control-plane certificates are managed by kubeadm."
info "Renew the certificates and restart the control-plane static Pods."
