#!/usr/bin/env bash
# Restores the environment after the "Cluster DNS customization" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n03
BACKUP="$SCRIPT_DIR/coredns-corefile.orig"

if [[ -s "$BACKUP" ]]; then
  info "Restoring the original CoreDNS Corefile..."
  coredns_set_corefile "$BACKUP" || warn "Could not restore the CoreDNS Corefile."
fi
rm -f "$BACKUP"

info "Deleting namespace $NS..."
delete_namespaces "$NS"
info "Reset complete."
