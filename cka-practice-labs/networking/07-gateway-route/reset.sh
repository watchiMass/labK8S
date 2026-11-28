#!/usr/bin/env bash
# Restores the environment after the "Gateway route" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n07

info "Deleting namespace $NS (the Gateway API CRDs stay installed)..."
delete_namespaces "$NS"

info "Reset complete."
