#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl get service nodeport-service -n relative -o json | python3 -c 'import json,sys; s=json.load(sys.stdin); assert s["spec"]["type"]=="NodePort" and any(p["port"]==80 and p["targetPort"]==80 and p["nodePort"]==30080 and p["protocol"]=="TCP" for p in s["spec"]["ports"])'
kubectl get deployment nodeport-deployment -n relative -o json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert any(p.get("name")=="http" and p["containerPort"]==80 and p["protocol"]=="TCP" for c in d["spec"]["template"]["spec"]["containers"] for p in c.get("ports",[]))'
