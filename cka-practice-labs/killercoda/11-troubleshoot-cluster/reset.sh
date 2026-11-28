#!/usr/bin/env bash
set -euo pipefail

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"

NODE_NAME="${NODE_NAME:-$(cat "$STATE_DIR/cka-11-worker" 2>/dev/null || true)}"
if [[ -z "$NODE_NAME" ]]; then
  echo "Specify the worker used: NODE_NAME=<worker> bash reset.sh" >&2
  exit 2
fi

ssh -o BatchMode=yes "$NODE_NAME" 'sudo -n systemctl start kubelet'
kubectl delete pod test-dns --ignore-not-found=true
rm -f "$STATE_DIR/cka-11-worker"
