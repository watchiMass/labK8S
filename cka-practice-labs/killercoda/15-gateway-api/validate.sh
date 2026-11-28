#!/usr/bin/env bash
set -euo pipefail

NS=exercise-15

kubectl get gateway web-gateway -n "$NS" -o json | python3 -c '
import json, sys
g = json.load(sys.stdin)
assert g["spec"].get("gatewayClassName"), "gatewayClassName missing"
listeners = g["spec"].get("listeners", [])
assert any(l.get("port") == 80 and l.get("protocol") == "HTTP" for l in listeners), listeners
'

kubectl get httproute web-route -n "$NS" -o json | python3 -c '
import json, sys
r = json.load(sys.stdin)
assert any(p.get("name") == "web-gateway" for p in r["spec"].get("parentRefs", [])), r["spec"].get("parentRefs")
rules = r["spec"].get("rules", [])
assert any(
    any(m.get("path", {}).get("type") == "PathPrefix" and m.get("path", {}).get("value") == "/" for m in rule.get("matches", []))
    and any(b.get("name") == "web-svc" and b.get("port") == 80 for b in rule.get("backendRefs", []))
    for rule in rules
), rules
'

kubectl get deployment web -n "$NS" -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["replicas"] == 2, d["spec"]["replicas"]
assert d.get("status", {}).get("readyReplicas", 0) == 2, d.get("status", {})
'
kubectl get service web-svc -n "$NS" -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert any(p["port"] == 80 for p in s["spec"]["ports"]), s["spec"]["ports"]
'
echo "Gateway and HTTPRoute specifications conform; backend web-svc:80 ready."
