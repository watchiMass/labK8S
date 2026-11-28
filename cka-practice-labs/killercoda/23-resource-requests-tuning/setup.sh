#!/usr/bin/env bash
set -euo pipefail

kubectl cluster-info >/dev/null

node_count="$(kubectl get nodes --no-headers | wc -l)"
if (( node_count < 2 )); then
  echo "This exercise requires at least 2 nodes with limited resources." >&2
  exit 1
fi

kubectl get nodes -o json | python3 -c '
import json, sys
nodes = json.load(sys.stdin)["items"]
for n in nodes:
    alloc = n["status"]["allocatable"]
    print(n["metadata"]["name"], "cpu=" + alloc.get("cpu", "?"), "memory=" + alloc.get("memory", "?"))
'
echo "Verify that 3 pods x 512Mi/500m do not all fit before you start."
