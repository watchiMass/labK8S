#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

BACKUP=${STATE_DIR}/cka-prep-46-default-classes
if [[ ! -s "$BACKUP" ]]; then
  echo "Backup not found. Run setup.sh before reset.sh." >&2
  exit 1
fi

kubectl delete storageclass local-storage --ignore-not-found=true

while IFS=$'\t' read -r name value; do
  if [[ "$value" == __MISSING__ ]]; then
    kubectl annotate storageclass "$name" storageclass.kubernetes.io/is-default-class- 2>/dev/null || true
  else
    kubectl annotate storageclass "$name" storageclass.kubernetes.io/is-default-class="$value" --overwrite
  fi
done < "$BACKUP"

rm -f "$BACKUP"
