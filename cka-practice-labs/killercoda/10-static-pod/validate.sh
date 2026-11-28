#!/usr/bin/env bash
set -euo pipefail

MANIFEST_DIR="$(sudo grep -E '^staticPodPath:' /var/lib/kubelet/config.yaml 2>/dev/null | awk '{print $2}' | tr -d '"' || true)"
MANIFEST_DIR="${MANIFEST_DIR:-/etc/kubernetes/manifests}"

sudo test -f "$MANIFEST_DIR/static-web.yaml"
kubectl get pods -A -o json | python3 -c '
import json, sys
items = json.load(sys.stdin)["items"]
assert any(
    p["metadata"]["name"].startswith("static-web-")
    and p.get("status", {}).get("phase") == "Running"
    for p in items
), "static pod static-web-* not found or not Running"
'
echo "Manifest static-web.yaml present in $MANIFEST_DIR and pod static-web-* Running."
