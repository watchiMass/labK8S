#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

value=$(kubectl get deployment drain-test -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment drain-test has 6 replicas" "$value" "6"

value=$(kubectl get deployment drain-test -o jsonpath='{.status.availableReplicas}' 2>/dev/null || true)
check_eq "Deployment drain-test has 6 available replicas" "$value" "6"

MARKER=${STATE_DIR}/cka-08-node-state
if [[ -r "$MARKER" ]]; then
  mapfile -t STATE < "$MARKER"
  NODE_NAME="${STATE[0]:-}"
  if [[ -n "$NODE_NAME" ]]; then
    node_uncordoned() {
      kubectl get node "$NODE_NAME" >/dev/null 2>&1 || return 1
      [[ "$(kubectl get node "$NODE_NAME" -o jsonpath='{.spec.unschedulable}' 2>/dev/null)" != "true" ]]
    }
    check "Node $NODE_NAME is not cordoned" node_uncordoned
  fi
fi

summary
