#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"
MARKER="$STATE_DIR/cka-15-gatewayclass"

need_kubectl
ensure_gateway_api

if [[ -z "$(kubectl get gatewayclass -o name 2>/dev/null)" ]]; then
  cat <<'EOF' | kubectl apply -f - >/dev/null
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: cka-gateway-class
spec:
  controllerName: example.net/cka-gateway-controller
EOF
  touch "$MARKER"
  echo "No Gateway controller installed: GatewayClass 'cka-gateway-class' created for the exercise."
fi

echo "No initial objects to create: start the tasks in README.md."
