#!/usr/bin/env bash
set -euo pipefail

NS=exercise-17

kubectl get pod broken-app -n "$NS" -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["status"]["phase"] == "Running", p["status"]
ephemeral = p["spec"].get("ephemeralContainers", [])
assert any(c.get("image") == "busybox:1.36" and c.get("targetContainerName") == "broken-app" for c in ephemeral), "no busybox:1.36 debug container attached to broken-app"
'
echo "Part A: debug container attached to broken-app (--target=broken-app)."

echo "Part B: manual verification required (node debug session, chroot /host, systemctl status kubelet)."
NODE_DEBUG="$(kubectl get pods -A -o json | python3 -c '
import json, sys
pods = json.load(sys.stdin)["items"]
names = [p["metadata"]["namespace"] + "/" + p["metadata"]["name"] for p in pods if p["metadata"]["name"].startswith("node-debugger-")]
print(" ".join(names))
')"
if [[ -n "$NODE_DEBUG" ]]; then
  echo "Node debug pod(s) detected: $NODE_DEBUG"
else
  echo "No node-debugger-* pod remains (it may have been deleted at the end of the session)."
fi
echo "OK: part A verified, part B must be confirmed manually."
