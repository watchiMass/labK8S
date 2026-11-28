#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl get hpa apache-server -n autoscale -o json | python3 -c 'import json,sys; h=json.load(sys.stdin); s=h["spec"]; assert s["scaleTargetRef"]["name"]=="apache-deployment" and s["minReplicas"]==1 and s["maxReplicas"]==4 and s["metrics"][0]["resource"]["target"]["averageUtilization"]==50 and s["behavior"]["scaleDown"]["stabilizationWindowSeconds"]==30'
