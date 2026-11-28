#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

MARKER=${STATE_DIR}/cka-prep-43-gateway-api-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker missing; nothing is deleted to protect existing resources." >&2
  exit 1
fi

kubectl delete httproute web-route --ignore-not-found=true
kubectl delete gateway web-gateway --ignore-not-found=true
kubectl delete ingress web --ignore-not-found=true
MOCK_CLASS_MARKER=${STATE_DIR}/cka-prep-43-gatewayclass-mock
if [[ -f "$MOCK_CLASS_MARKER" ]]; then
  kubectl delete gatewayclass nginx-class --ignore-not-found=true
  rm -f "$MOCK_CLASS_MARKER"
fi
kubectl delete deployment web-deployment --ignore-not-found=true
kubectl delete service web-service --ignore-not-found=true
kubectl delete secret web-tls --ignore-not-found=true
printf '%s\n' "The Gateway API CRDs are kept because they can be shared."
rm -f "$MARKER"
