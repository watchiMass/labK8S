#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-42-taints-setup
kubectl get node node01 >/dev/null
if [[ -e "$MARKER" ]]; then
  echo "Setup marker already exists; run reset.sh before restarting." >&2
  exit 1
fi
if ! kubectl get node node01 -o json | python3 -c 'import json,sys; assert not any(t["key"]=="PERMISSION" for t in json.load(sys.stdin)["spec"].get("taints",[]))'; then
  echo "Setup marker or PERMISSION taint already exists; refusing to overwrite." >&2
  exit 1
fi
touch "$MARKER"
echo "Node node01 is ready for the taint exercise."
