#!/usr/bin/env bash
set -euo pipefail

helm status web -n exercise-13 >/dev/null

kubectl get deployment -n exercise-13 -o json | python3 -c '
import json, sys
items = json.load(sys.stdin)["items"]
assert items, "no Deployment in exercise-13"
assert any(
    d["spec"].get("replicas") == 2 and d.get("status", {}).get("readyReplicas", 0) == 2
    for d in items
), [
    (d["metadata"]["name"], d["spec"].get("replicas"), d.get("status", {}).get("readyReplicas", 0))
    for d in items
]
'

kubectl get pods -n exercise-13 --no-headers | grep -q .
echo "Helm release web compliant: deployment with 2 ready replicas after the rollback."
