#!/usr/bin/env bash
set -euo pipefail

kubectl get pod web -n exercise-01 -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["status"]["phase"] == "Running", p["status"]["phase"]
labels = p["metadata"].get("labels", {})
assert labels.get("app") == "web", labels
assert labels.get("version") == "v1", labels
assert "tier" not in labels, "the tier label must have been removed"
r = p["spec"]["containers"][0].get("resources", {})
assert r.get("requests", {}).get("memory") == "64Mi", r
assert r.get("requests", {}).get("cpu") == "100m", r
assert r.get("limits", {}).get("memory") == "128Mi", r
assert r.get("limits", {}).get("cpu") == "250m", r
assert p.get("status", {}).get("podIP"), "the pod has no IP"
'
echo "Pod web compliant: Running, labels app=web/version=v1, requests/limits and IP."
