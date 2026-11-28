#!/usr/bin/env bash
# Restores the environment after the "TLS and isolation" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

info "Deleting namespace cka-n11..."
delete_namespaces cka-n11

info "Removing the generated certificate and recorded endpoints..."
rm -f "$SCRIPT_DIR/tls.crt" "$SCRIPT_DIR/tls.key" \
  "$SCRIPT_DIR/nodeip.txt" "$SCRIPT_DIR/https-nodeport.txt"

info "Reset complete. The ingress-nginx controller is left installed."
