#!/usr/bin/env bash
# Restores the environment after the "Control-plane certificate renewal"
# exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

info "Removing the exercise output files..."
rm -f "$SCRIPT_DIR/cert-expiration.txt" "$SCRIPT_DIR/before.txt"

# Certificate renewal is idempotent, keeps the cluster CA unchanged and is
# harmless, so it is intentionally not reverted.
info "The renewed certificates are kept (renewal is harmless and idempotent)."
info "Reset complete."
