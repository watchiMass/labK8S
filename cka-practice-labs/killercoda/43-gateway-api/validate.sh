#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl get gateway web-gateway -o json | python3 -c 'import json,sys; g=json.load(sys.stdin); assert g["spec"]["gatewayClassName"]=="nginx-class" and any(l.get("hostname")=="gateway.web.k8s.local" and l.get("tls",{}).get("mode")=="Terminate" and any(ref.get("name")=="web-tls" for ref in l.get("tls",{}).get("certificateRefs",[])) for l in g["spec"]["listeners"])'
kubectl get httproute web-route -o json | python3 -c 'import json,sys; r=json.load(sys.stdin); assert "gateway.web.k8s.local" in r["spec"]["hostnames"] and any(x["name"]=="web-gateway" for x in r["spec"]["parentRefs"]) and any(b["name"]=="web-service" and b.get("port")==80 for rule in r["spec"]["rules"] for b in rule["backendRefs"])'
