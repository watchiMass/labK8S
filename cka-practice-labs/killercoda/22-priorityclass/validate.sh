#!/usr/bin/env bash
set -euo pipefail

kubectl get priorityclass cka22-high-priority -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["value"] == 1000, p["value"]
assert p.get("preemptionPolicy") == "PreemptLowerPriority", p.get("preemptionPolicy")
'
kubectl get priorityclass cka22-low-priority -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["value"] == 10, p["value"]
assert p.get("preemptionPolicy") == "Never", p.get("preemptionPolicy")
'

kubectl get pod critical-app -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["status"]["phase"] == "Running", p["status"]
assert p["spec"].get("priorityClassName") == "cka22-high-priority", p["spec"].get("priorityClassName")
assert p["spec"].get("priority") == 1000, p["spec"].get("priority")
'
kubectl get pod background-job -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["status"]["phase"] == "Running", p["status"]
assert p["spec"].get("priorityClassName") == "cka22-low-priority", p["spec"].get("priorityClassName")
assert p["spec"].get("priority") == 10, p["spec"].get("priority")
'
echo "PriorityClasses and pods are compliant (expected values 1000/10 and preemptionPolicy)."
