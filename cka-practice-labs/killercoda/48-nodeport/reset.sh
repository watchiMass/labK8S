#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

MARKER=${STATE_DIR}/cka-prep-48-nodeport-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker missing; nothing is deleted to protect existing resources." >&2
  exit 1
fi

kubectl delete namespace relative --ignore-not-found=true
rm -f "$MARKER"
