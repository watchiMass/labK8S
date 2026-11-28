#!/usr/bin/env bash
# Restores the environment after the "Service reachability" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t05
info "Deleting namespace $NS..."
delete_namespaces "$NS"
rm -f "$SCRIPT_DIR/clusterip.txt"
info "Reset complete."
