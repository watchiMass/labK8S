#!/usr/bin/env bash
# Restores the environment after the "Service types" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n01

info "Deleting namespace $NS..."
delete_namespaces "$NS"
info "Reset complete."
