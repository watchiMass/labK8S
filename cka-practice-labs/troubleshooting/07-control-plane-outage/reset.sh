#!/usr/bin/env bash
# Restores the environment after the "Control-plane outage" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_root_or_sudo
need_cmd kubectl

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP="$SCRIPT_DIR/kube-apiserver.yaml.orig"
NS=cka-t07

api_ready() {
  kubectl get --raw=/readyz >/dev/null 2>&1
}

if [[ -f "$BACKUP" ]]; then
  info "Restoring the kube-apiserver manifest from $BACKUP..."
  $SUDO cp "$BACKUP" "$MANIFEST"
  info "Waiting for the API to become ready (up to 180 s)..."
  if ! wait_until 180 api_ready; then
    warn "The API did not become ready after restoring the manifest."
  fi
else
  warn "No kube-apiserver manifest backup found; nothing to restore."
fi

if api_ready; then
  info "Deleting namespace $NS..."
  delete_namespaces "$NS"
else
  warn "The API is still unreachable; skipping namespace cleanup."
fi

rm -f "$BACKUP"
info "Reset complete."
