#!/usr/bin/env bash
# Restores the environment after the "Kustomize production overlay" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a08

delete_namespaces "$NS"
rm -rf "$SCRIPT_DIR/base" "$SCRIPT_DIR/overlays"

info "Reset complete."
