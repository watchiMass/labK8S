#!/usr/bin/env bash
# Restores the environment after the "Catalog rollout blocked" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t04
info "Deleting namespace $NS..."
delete_namespaces "$NS"

info "Reset complete."
