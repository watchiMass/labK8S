#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-28-network-policy-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker absent; nothing is deleted to protect existing resources." >&2
  exit 1
fi

kubectl delete namespace frontend backend database --ignore-not-found=true
rm -f "$MARKER"
