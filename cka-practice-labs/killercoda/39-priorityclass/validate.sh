#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl get deployment busybox-logger -n priority -o jsonpath='{.spec.template.spec.priorityClassName}' | grep -Fx high-priority
kubectl get priorityclass high-priority -o json >/dev/null
kubectl get priorityclass -o json | python3 -c 'import json,sys; d=json.load(sys.stdin)["items"]; p={x["metadata"]["name"]:x["value"] for x in d if x["metadata"]["name"] not in ("system-node-critical","system-cluster-critical") and x["metadata"]["name"]!="high-priority"}; assert p and next(x["value"] for x in d if x["metadata"]["name"]=="high-priority")==max(p.values())-1'
