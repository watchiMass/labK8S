#!/usr/bin/env bash
set -euo pipefail

NS=exercise-32

kubectl get deployment payments -n "$NS" -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["template"]["metadata"]["labels"].get("app") == "payments", d["spec"]["template"]["metadata"]["labels"]
assert d["spec"]["selector"]["matchLabels"].get("app") == "payments", d["spec"]["selector"]
'
kubectl get service payments -n "$NS" -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert s["spec"]["selector"].get("app") == "payments", s["spec"]["selector"]
assert any(p["port"] == 80 and p["targetPort"] == 80 for p in s["spec"]["ports"]), s["spec"]["ports"]
'

kubectl get endpointslices -n "$NS" \
  -l kubernetes.io/service-name=payments -o json | python3 -c '
import json, sys
items = json.load(sys.stdin)["items"]
ready = {
    address
    for slice in items
    for endpoint in slice.get("endpoints", [])
    if endpoint.get("conditions", {}).get("ready") is True
    for address in endpoint.get("addresses", [])
}
assert len(ready) == 2, ready
'

kubectl exec netcheck -n "$NS" -- nslookup payments.exercise-32.svc.cluster.local
RESPONSE="$(kubectl exec netcheck -n "$NS" -- wget -qO- -T 3 http://payments.exercise-32.svc.cluster.local)"
grep -q 'Welcome to nginx' <<< "$RESPONSE"
echo "Service payments fixed without modifying the Deployment; DNS and HTTP work."
