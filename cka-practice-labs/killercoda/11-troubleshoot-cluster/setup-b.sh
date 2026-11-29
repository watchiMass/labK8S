#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
BACKUP="$STATE_DIR/cka-11-coredns-corefile"
BROKEN_CORE_FILE="$(mktemp)"
trap 'rm -f "$BROKEN_CORE_FILE"' EXIT

need_kubectl
mkdir -p "$STATE_DIR"
[[ ! -e "$BACKUP" ]] || die "Scenario B backup exists at $BACKUP; run SCENARIO=B bash reset.sh first."

corefile="$(coredns_get_corefile)"
[[ -n "$corefile" ]] || die "Could not read the CoreDNS Corefile from kube-system/coredns."

printf '%s\n' "$corefile" > "$BACKUP"
printf '%s\n' "$corefile" > "$BROKEN_CORE_FILE"
printf '\ncka11-invalid-directive\n' >> "$BROKEN_CORE_FILE"

coredns_set_corefile "$BROKEN_CORE_FILE"
echo "Scenario B applied: CoreDNS has an invalid Corefile directive."
echo "Restore it with: SCENARIO=B bash \"$SCRIPT_DIR/reset.sh\""
