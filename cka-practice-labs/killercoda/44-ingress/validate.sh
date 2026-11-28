#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl get service echo-service -n echo-sound -o json | python3 -c 'import json,sys; s=json.load(sys.stdin); assert s["spec"]["type"]=="NodePort" and any(p["port"]==8080 and p["protocol"]=="TCP" and p.get("nodePort") for p in s["spec"]["ports"])'
INGRESS_CLASS="$(kubectl get ingress echo -n echo-sound -o jsonpath='{.spec.ingressClassName}')"
test -n "$INGRESS_CLASS"
kubectl get ingressclass "$INGRESS_CLASS" >/dev/null
kubectl get ingress echo -n echo-sound -o json | python3 -c 'import json,sys; i=json.load(sys.stdin); assert i["spec"]["ingressClassName"] and any(r.get("host")=="example.org" and any(p["path"]=="/echo" for p in r["http"]["paths"]) for r in i["spec"]["rules"])'
