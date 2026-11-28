#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP=${STATE_DIR}/cka-exercise-29-kube-apiserver.yaml.bak
if ! sudo test -f "$BACKUP"; then
  echo "Backup not found; no automatic restore was performed." >&2
  exit 1
fi

sudo cp "$BACKUP" "$MANIFEST"
sudo rm -f "$BACKUP"
echo "Original manifest restored; wait for the API server to come back."
