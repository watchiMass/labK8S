#!/usr/bin/env bash
# Restores the environment after the "Egress policy" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

CLIENT_NS=cka-n06
TARGET_NS=cka-n06-target
EXT_NS=cka-n06-ext

info "Deleting namespaces $CLIENT_NS, $TARGET_NS and $EXT_NS..."
delete_namespaces "$CLIENT_NS" "$TARGET_NS" "$EXT_NS"

rm -f "$SCRIPT_DIR/ext-allowed-ip.txt" "$SCRIPT_DIR/ext-blocked-ip.txt" "$SCRIPT_DIR/nodeip.txt"

info "Reset complete."
