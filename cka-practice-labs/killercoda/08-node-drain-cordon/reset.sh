#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-08-node-state
if [[ ! -s "$MARKER" ]]; then
  echo "Backup not found; no node was modified." >&2
  exit 1
fi
mapfile -t NODE_STATE < "$MARKER"
if [[ "${#NODE_STATE[@]}" -ne 2 ]]; then
  echo "Invalid state backup; manual restore required." >&2
  exit 1
fi
NODE_NAME="${NODE_STATE[0]}"
if [[ "${NODE_STATE[1]}" == true ]]; then
  kubectl cordon "$NODE_NAME"
else
  kubectl uncordon "$NODE_NAME"
fi
kubectl delete deployment drain-test --ignore-not-found=true
rm -f "$MARKER"
