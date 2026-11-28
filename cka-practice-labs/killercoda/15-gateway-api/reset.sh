#!/usr/bin/env bash
set -euo pipefail

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"

kubectl delete namespace exercise-15 --ignore-not-found=true
if [[ -f "$STATE_DIR/cka-15-gatewayclass" ]]; then
  kubectl delete gatewayclass cka-gateway-class --ignore-not-found=true
  rm -f "$STATE_DIR/cka-15-gatewayclass"
fi
