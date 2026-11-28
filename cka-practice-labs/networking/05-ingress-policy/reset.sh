#!/usr/bin/env bash
# Restores the environment after the "Ingress policy" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

APP=cka-n05
MON=cka-n05-mon

info "Deleting namespaces $APP and $MON..."
delete_namespaces "$APP" "$MON"

info "Reset complete."
