#!/usr/bin/env bash
set -euo pipefail

kubectl get deployment webapp -n exercise-06 -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["replicas"] == 3, d["spec"]["replicas"]
strategy = d["spec"]["strategy"]
assert strategy["type"] == "RollingUpdate", strategy
rolling = strategy["rollingUpdate"]
assert int(rolling["maxSurge"]) == 1, rolling
assert int(rolling["maxUnavailable"]) == 0, rolling
image = d["spec"]["template"]["spec"]["containers"][0]["image"]
assert image == "nginx:1.28", image
annotations = d["metadata"].get("annotations", {})
assert annotations.get("kubernetes.io/change-cause"), annotations
status = d.get("status", {})
assert status.get("readyReplicas", 0) == 3, status
'
kubectl rollout history deployment/webapp -n exercise-06
echo "Deployment webapp compliant: 3 replicas, RollingUpdate 1/0, image restored to nginx:1.28."
