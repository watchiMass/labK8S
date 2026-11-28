#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MANIFEST_DIR="$(sudo grep -E '^staticPodPath:' /var/lib/kubelet/config.yaml 2>/dev/null | awk '{print $2}' | tr -d '"' || true)"
MANIFEST_DIR="${MANIFEST_DIR:-/etc/kubernetes/manifests}"
MARKER=${STATE_DIR}/cka-10-static-pod-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker absent; no manifest was deleted." >&2
  exit 1
fi

sudo rm -f "$MANIFEST_DIR/static-web.yaml"
rm -f "$MARKER"
