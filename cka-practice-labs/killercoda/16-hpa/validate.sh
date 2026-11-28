#!/usr/bin/env bash
set -euo pipefail

NS=exercise-16

kubectl get hpa load-app-hpa -n "$NS" -o json | python3 -c '
import json, sys
h = json.load(sys.stdin)
s = h["spec"]
assert s["scaleTargetRef"]["name"] == "load-app", s["scaleTargetRef"]
assert s["minReplicas"] == 1 and s["maxReplicas"] == 5, s
metric = s["metrics"][0]["resource"]
assert metric["target"]["type"] == "Utilization", metric["target"]
assert metric["target"]["averageUtilization"] == 50, metric["target"]
'

kubectl get deployment load-app -n "$NS" -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["replicas"] >= 1, d["spec"]["replicas"]
r = d["spec"]["template"]["spec"]["containers"][0]["resources"]
assert r["requests"]["cpu"] == "50m", r
assert r["limits"]["cpu"] == "100m", r
'

kubectl get svc load-svc -n "$NS" -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert any(p["port"] == 80 for p in s["spec"]["ports"]), s["spec"]["ports"]
'

kubectl get pods -n "$NS" --no-headers | grep -q .
echo "HPA load-app-hpa compliant (type Utilization, 50%, min 1 / max 5)."
echo "Scale-up/scale-down under load still needs manual observation (see Verify)."
