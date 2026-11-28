#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

LAB_MARKER=${STATE_DIR}/cka-prep-37-hpa-setup
METRICS_MARKER=${STATE_DIR}/cka-prep-37-metrics-server-created
METRICS_MANIFEST=https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.7.2/components.yaml

if [[ ! -f "$LAB_MARKER" ]]; then
  echo "Setup marker missing; nothing is deleted to protect existing resources." >&2
  exit 1
fi

kubectl delete namespace autoscale --ignore-not-found=true
if [[ -f "$METRICS_MARKER" ]]; then
  kubectl delete -f "$METRICS_MANIFEST" --ignore-not-found=true
  rm -f "$METRICS_MARKER"
fi
rm -f "$LAB_MARKER"
