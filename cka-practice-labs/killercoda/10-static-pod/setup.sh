#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MANIFEST_DIR="$(sudo grep -E '^staticPodPath:' /var/lib/kubelet/config.yaml 2>/dev/null | awk '{print $2}' | tr -d '"' || true)"
MANIFEST_DIR="${MANIFEST_DIR:-/etc/kubernetes/manifests}"
MARKER=${STATE_DIR}/cka-10-static-pod-setup
kubectl cluster-info >/dev/null
if [[ ! -d "$MANIFEST_DIR" ]]; then
  echo "staticPodPath directory not found ($MANIFEST_DIR); run setup.sh on a kubeadm node." >&2
  exit 1
fi
if [[ -e "$MANIFEST_DIR/static-web.yaml" ]]; then
  echo "$MANIFEST_DIR/static-web.yaml already exists; do not overwrite it." >&2
  exit 1
fi
if [[ -e "$MARKER" ]]; then
  echo "Setup marker already exists; run reset.sh before restarting." >&2
  exit 1
fi
touch "$MARKER"

echo "Static manifests directory detected: $MANIFEST_DIR"
