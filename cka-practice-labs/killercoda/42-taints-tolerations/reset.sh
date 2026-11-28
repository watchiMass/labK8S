#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

MARKER=${STATE_DIR}/cka-prep-42-taints-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker missing; no taint is modified." >&2
  exit 1
fi
kubectl get node node01 -o json | python3 -c 'import json,sys; ts=[t for t in json.load(sys.stdin)["spec"].get("taints",[]) if t["key"]=="PERMISSION"]; assert not ts or all(t.get("value")=="granted" and t.get("effect")=="NoSchedule" for t in ts)'
if kubectl get node node01 -o json | python3 -c 'import json,sys; sys.exit(0 if any(t["key"]=="PERMISSION" for t in json.load(sys.stdin)["spec"].get("taints",[])) else 1)'; then
  kubectl taint node node01 PERMISSION=granted:NoSchedule-
fi
kubectl delete pod node01-pod --ignore-not-found=true
rm -f "$MARKER"
echo "Taint PERMISSION removed (if present) and pod node01-pod deleted."
