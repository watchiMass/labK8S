#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

BACKUP=${STATE_DIR}/cka-prep-46-default-classes
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
need_kubectl
if [[ -e "$BACKUP" ]]; then
  echo "Backup already present; run reset.sh before starting over." >&2
  exit 1
fi
if kubectl get storageclass local-storage >/dev/null 2>&1; then
  echo "StorageClass local-storage already exists; do not overwrite it." >&2
  exit 1
fi
ensure_local_path

kubectl get storageclass -o json | python3 -c '
import json
import sys

items = json.load(sys.stdin)["items"]
for item in items:
    name = item["metadata"]["name"]
    value = item.get("metadata", {}).get("annotations", {}).get(
        "storageclass.kubernetes.io/is-default-class", "__MISSING__"
    )
    print(f"{name}\t{value}")
' > "$BACKUP"
if [[ ! -s "$BACKUP" ]]; then
  rm -f "$BACKUP"
  echo "No existing StorageClass; this lab requires at least one to mark as default." >&2
  exit 1
fi

echo "State of the default StorageClasses saved."
