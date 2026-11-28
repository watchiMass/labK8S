#!/usr/bin/env bash
# Restores the environment after the "External endpoints" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

EXT=cka-n02-ext
NS=cka-n02
TARGET_FILE="$SCRIPT_DIR/target-ip.txt"

info "Deleting namespaces $EXT and $NS..."
delete_namespaces "$EXT" "$NS"

rm -f "$TARGET_FILE"
info "Reset complete."
