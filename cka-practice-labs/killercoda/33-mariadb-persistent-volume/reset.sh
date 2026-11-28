#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

MARKER=${STATE_DIR}/cka-prep-33-mariadb-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker missing; nothing is deleted to protect existing resources." >&2
  exit 1
fi

kubectl delete namespace mariadb --ignore-not-found=true
kubectl delete persistentvolume mariadb-pv --ignore-not-found=true
rm -f "$HOME/mariadb-deploy.yaml" "$MARKER"
printf '%s\n' "The hostPath content /mnt/data/mariadb is intentionally preserved."
