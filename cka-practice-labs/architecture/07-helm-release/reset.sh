#!/usr/bin/env bash
# Restores the environment after the "Helm release lifecycle" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a07
CHART_DIR="$SCRIPT_DIR/chart"

if command -v helm >/dev/null 2>&1; then
  info "Uninstalling release $NS/storefront (if present)..."
  helm -n "$NS" uninstall storefront >/dev/null 2>&1 || true
else
  warn "helm is not installed; removing the namespace is enough to drop the release."
fi

delete_namespaces "$NS"
rm -rf "$CHART_DIR"

info "Reset complete."
