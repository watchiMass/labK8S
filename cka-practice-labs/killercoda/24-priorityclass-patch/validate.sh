#!/usr/bin/env bash
set -euo pipefail

NS=exercise-24

kubectl get priorityclass cka24-high-priority -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["value"] == 999999999, p["value"]
assert p.get("description") == "Critical workload", p.get("description")
'
kubectl get priorityclass cka24-low-priority -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["value"] == 10, p["value"]
'

kubectl get deployment critical-app -n "$NS" -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["template"]["spec"].get("priorityClassName") == "cka24-high-priority", d["spec"]["template"]["spec"].get("priorityClassName")
'
kubectl get deployment background-app -n "$NS" -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["spec"]["template"]["spec"].get("priorityClassName") == "cka24-low-priority", d["spec"]["template"]["spec"].get("priorityClassName")
'

kubectl get pod -n "$NS" -l app=critical-app -o json | python3 -c '
import json, sys
pods = json.load(sys.stdin)["items"]
assert pods, "no critical-app Pod"
assert pods[0]["status"]["phase"] == "Running", pods[0]["status"]
assert pods[0]["spec"].get("priorityClassName") == "cka24-high-priority", pods[0]["spec"].get("priorityClassName")
assert pods[0]["spec"].get("priority") == 999999999, pods[0]["spec"].get("priority")
'
kubectl get pod -n "$NS" -l app=background-app -o json | python3 -c '
import json, sys
pods = json.load(sys.stdin)["items"]
assert pods, "no background-app Pod"
assert pods[0]["status"]["phase"] == "Running", pods[0]["status"]
assert pods[0]["spec"].get("priorityClassName") == "cka24-low-priority", pods[0]["spec"].get("priorityClassName")
assert pods[0]["spec"].get("priority") == 10, pods[0]["spec"].get("priority")
'
echo "PriorityClasses, patch, and priority pods are compliant."
