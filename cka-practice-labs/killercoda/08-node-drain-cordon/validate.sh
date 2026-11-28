#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

kubectl get deployment drain-test -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["replicas"] == 6, d["spec"]["replicas"]
assert d.get("status", {}).get("availableReplicas", 0) == 6, d.get("status", {})
'

MARKER=${STATE_DIR}/cka-08-node-state
if [[ -r "$MARKER" ]]; then
  mapfile -t STATE < "$MARKER"
  NODE_NAME="${STATE[0]:-}"
  if [[ -n "$NODE_NAME" ]]; then
    kubectl get node "$NODE_NAME" -o json | python3 -c '
import json, sys
n = json.load(sys.stdin)
assert not n["spec"].get("unschedulable", False), "the node is still cordoned"
'
    echo "Node $NODE_NAME uncordoned."
  fi
fi

kubectl get pods -o wide
echo "Deployment drain-test has 6 available replicas; the saved node is schedulable."
