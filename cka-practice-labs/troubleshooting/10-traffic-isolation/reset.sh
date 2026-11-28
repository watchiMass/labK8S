#!/usr/bin/env bash
# Restores the environment after the "Traffic isolation" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

info "Deleting namespaces cka-t10-app, cka-t10-admin and cka-t10-blocked..."
delete_namespaces cka-t10-app cka-t10-admin cka-t10-blocked
info "Reset complete."
