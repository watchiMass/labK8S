#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

MARKER=${STATE_DIR}/cka-prep-49-tls-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker missing; nothing is deleted to protect existing resources." >&2
  exit 1
fi

kubectl delete namespace nginx-static --ignore-not-found=true
if [[ -f ${STATE_DIR}/cka-prep-49-hosts.bak ]]; then
  sudo cp ${STATE_DIR}/cka-prep-49-hosts.bak /etc/hosts
  sudo rm -f ${STATE_DIR}/cka-prep-49-hosts.bak
fi
rm -f "$MARKER"
