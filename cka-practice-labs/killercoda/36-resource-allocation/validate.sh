#!/usr/bin/env bash
set -euo pipefail

kubectl rollout status deployment/wordpress-resources --timeout=180s
kubectl get deployment wordpress-resources -o json | python3 -c '
import json, sys

def cpu_m(value):
    return float(value[:-1]) if value.endswith("m") else float(value) * 1000

def mem_b(value):
    units = {"Ki": 1024, "Mi": 1024 ** 2, "Gi": 1024 ** 3, "K": 1000, "M": 1000 ** 2, "G": 1000 ** 3}
    for unit, factor in units.items():
        if value.endswith(unit):
            return float(value[:-len(unit)]) * factor
    return float(value)

d = json.load(sys.stdin)
s = d["spec"]["template"]["spec"]
containers = s.get("initContainers", []) + s["containers"]
assert d["spec"]["replicas"] == 3, d["spec"]["replicas"]
assert d.get("status", {}).get("availableReplicas", 0) >= 3, d.get("status", {})
assert containers, "no containers"
for c in containers:
    resources = c.get("resources", {})
    assert "requests" in resources and "limits" in resources, resources
    assert cpu_m(resources["requests"]["cpu"]) > 0, resources
    assert mem_b(resources["requests"]["memory"]) > 0, resources
    assert resources["requests"] == containers[0]["resources"]["requests"], resources
    assert resources["limits"] == containers[0]["resources"]["limits"], resources
'
echo "Deployment wordpress-resources: 3 replicas, non-zero identical requests/limits."
