#!/usr/bin/env bash
set -euo pipefail

kubectl get nodes -o json | python3 -c '
import json, sys
nodes = json.load(sys.stdin)["items"]
assert nodes, "no nodes"
versions = {n["status"]["nodeInfo"]["kubeletVersion"] for n in nodes}
assert len(versions) == 1, f"different kubelet versions: {versions}"
assert all(
    any(c["type"] == "Ready" and c["status"] == "True" for c in n["status"].get("conditions", []))
    for n in nodes
), "at least one node is not Ready"
print("Common kubelet version:", versions.pop())
'

kubeadm version
kubelet --version
kubectl version --client
echo "All nodes are Ready and use the same kubelet version."
