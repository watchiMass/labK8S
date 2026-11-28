#!/usr/bin/env bash
set -euo pipefail

NS=exercise-19

for deploy in web-app api-app; do
  kubectl get deployment "$deploy" -n "$NS" -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["replicas"] == 2, d["spec"]["replicas"]
assert d.get("status", {}).get("readyReplicas", 0) == 2, d.get("status", {})
'
done

kubectl get svc web-service -n "$NS" -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert any(p["port"] == 80 and p["targetPort"] == 80 for p in s["spec"]["ports"]), s["spec"]["ports"]
'
kubectl get svc api-service -n "$NS" -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert any(p["port"] == 8080 and p["targetPort"] == 80 for p in s["spec"]["ports"]), s["spec"]["ports"]
'

for svc in web-service api-service; do
  kubectl get endpoints "$svc" -n "$NS" -o json | python3 -c '
import json, sys
e = json.load(sys.stdin)
addresses = [a for subset in e.get("subsets", []) for a in subset.get("addresses", [])]
assert addresses, "no ready endpoint for the Service"
'
done

kubectl get ingress app-ingress -n "$NS" -o json | python3 -c '
import json, sys
i = json.load(sys.stdin)
assert i["spec"].get("ingressClassName"), "spec.ingressClassName is missing"
paths = {}
for rule in i["spec"]["rules"]:
    for p in rule["http"]["paths"]:
        backend = p["backend"]["service"]
        paths[p["path"]] = (backend["name"], backend["port"]["number"], p.get("pathType"))
assert paths.get("/") == ("web-service", 80, "Prefix"), paths
api = [(v, k) for k, v in paths.items() if k == "/api" or k.startswith("/api/")]
assert api, paths
assert api[0][0] == ("api-service", 8080, "Prefix"), paths
'

kubectl get ingress app-ingress -n "$NS" -o wide
echo "Deployments, services, endpoints, and Ingress rules are compliant."
