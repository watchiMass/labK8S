#!/usr/bin/env bash
# Restores the environment after the "Ingress routing" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n04

info "Deleting namespace $NS..."
delete_namespaces "$NS"

rm -f "$SCRIPT_DIR/nodeport.txt" "$SCRIPT_DIR/nodeip.txt"
info "Reset complete. ingress-nginx is left installed."
