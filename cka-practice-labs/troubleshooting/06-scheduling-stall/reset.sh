#!/usr/bin/env bash
# Restores the environment after the "Scheduling stall" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
require_kubeadm_control_plane
need_root_or_sudo

NS=cka-t06
MANIFEST=/etc/kubernetes/manifests/kube-scheduler.yaml
BACKUP="$SCRIPT_DIR/kube-scheduler.yaml.orig"

if [[ -f "$BACKUP" ]]; then
  info "Restoring the original kube-scheduler manifest..."
  if $SUDO cp "$BACKUP" "$MANIFEST"; then
    info "Waiting for kube-scheduler to become Ready..."
    end=$((SECONDS + 120))
    while (( SECONDS < end )); do
      statuses=$(kubectl -n kube-system get pods -l component=kube-scheduler \
        -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null || true)
      if grep -q '^True$' <<<"$statuses"; then
        break
      fi
      sleep 2
    done
  else
    warn "Could not restore $MANIFEST."
  fi
fi

info "Deleting namespace $NS..."
delete_namespaces "$NS"
rm -f "$BACKUP"
info "Reset complete."
