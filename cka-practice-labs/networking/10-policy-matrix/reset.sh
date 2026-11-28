#!/usr/bin/env bash
# Restores the environment after the "Policy matrix" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

info "Deleting namespaces cka-n10-front, cka-n10-api, cka-n10-db and cka-n10-ops..."
delete_namespaces cka-n10-front cka-n10-api cka-n10-db cka-n10-ops
info "Reset complete."
