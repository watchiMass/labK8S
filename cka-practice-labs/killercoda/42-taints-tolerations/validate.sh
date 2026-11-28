#!/usr/bin/env bash
set -euo pipefail

kubectl get node node01 -o json | python3 -c '
import json, sys
n = json.load(sys.stdin)
assert any(t["key"] == "PERMISSION" and t.get("value") == "granted" and t["effect"] == "NoSchedule" for t in n["spec"].get("taints", []))
'

kubectl get pod node01-pod -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["status"]["phase"] == "Running", p["status"]
assert p["spec"].get("nodeName") == "node01", p["spec"].get("nodeName")
assert p["metadata"].get("labels", {}).get("exercise") == "cka-prep-42", p["metadata"].get("labels")
assert any(t.get("key") == "PERMISSION" and t.get("value") == "granted" and t.get("effect") == "NoSchedule" for t in p["spec"].get("tolerations", [])), p["spec"].get("tolerations")
'
echo "Taint PERMISSION=granted:NoSchedule present and pod node01-pod tolerates it and is scheduled on node01."
