#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

kubectl cluster-info >/dev/null

node_count="$(kubectl get nodes --no-headers | wc -l)"
if (( node_count < 2 )); then
  echo "This exercise requires at least one control plane and one worker." >&2
  exit 1
fi

if [[ -z "${NODE_NAME:-}" ]]; then
  NODE_NAME="$(kubectl get nodes -o json | python3 -c '
import json, sys
nodes = json.load(sys.stdin)["items"]
workers = [
    n["metadata"]["name"]
    for n in nodes
    if "node-role.kubernetes.io/control-plane" not in n["metadata"].get("labels", {})
]
print(workers[0] if workers else nodes[0]["metadata"]["name"])
')"
fi

MARKER=${STATE_DIR}/cka-08-node-state
if [[ -e "$MARKER" ]] || kubectl get deployment drain-test >/dev/null 2>&1; then
  echo "Setup marker or deployment drain-test already exists; refusing to overwrite." >&2
  exit 1
fi

NODE_STATE="$(kubectl get node "$NODE_NAME" -o jsonpath='{.spec.unschedulable}')"
printf '%s\n%s\n' "$NODE_NAME" "${NODE_STATE:-false}" > "$MARKER"
echo "Cordon state of $NODE_NAME saved; start the tasks."
