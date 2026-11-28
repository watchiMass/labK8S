#!/usr/bin/env bash
set -euo pipefail

kubectl get deployment app -n exercise-14 -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["replicas"] == 3, d["spec"]["replicas"]
assert d.get("status", {}).get("readyReplicas", 0) == 3, d.get("status", {})
assert d["spec"]["template"]["spec"]["containers"][0]["image"] == "nginx:1.27", d["spec"]["template"]["spec"]["containers"][0]["image"]
assert d["metadata"].get("labels", {}).get("env") == "staging", d["metadata"].get("labels")
'

kubectl get service app-svc -n exercise-14 -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert any(p["port"] == 80 for p in s["spec"]["ports"]), s["spec"]["ports"]
'
kubectl get pods -n exercise-14 -o wide
echo "Staging overlay compliant: 3 pods, label env=staging, service app-svc:80."
