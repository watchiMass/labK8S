#!/usr/bin/env bash
set -euo pipefail

NS=exercise-20
BASE=exercise-20-baseline
AUDIT=exercise-20-audit

label_value() {
  kubectl get namespace "$1" -o json | python3 -c '
import json, sys
ns = json.load(sys.stdin)
print(ns["metadata"].get("labels", {}).get("pod-security.kubernetes.io/'"$2"'", ""))
'
}

[[ "$(label_value "$NS" enforce)" == restricted ]] || { echo "FAIL: $NS must have enforce=restricted" >&2; exit 1; }
[[ "$(label_value "$BASE" enforce)" == baseline ]] || { echo "FAIL: $BASE must have enforce=baseline" >&2; exit 1; }
[[ "$(label_value "$AUDIT" audit)" == restricted ]] || { echo "FAIL: $AUDIT must have audit=restricted" >&2; exit 1; }
[[ "$(label_value "$AUDIT" warn)" == restricted ]] || { echo "FAIL: $AUDIT must have warn=restricted" >&2; exit 1; }
[[ -z "$(label_value "$AUDIT" enforce)" ]] || { echo "FAIL: $AUDIT must not have enforce" >&2; exit 1; }

kubectl wait --for=condition=Ready pod/safe-pod -n "$BASE" --timeout=120s
kubectl get pod safe-pod -n "$BASE" -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
sc = p["spec"].get("securityContext", {})
assert sc.get("runAsNonRoot") is True, sc
assert sc.get("runAsUser") == 1000, sc
'

kubectl wait --for=condition=Ready pod/audit-pod -n "$AUDIT" --timeout=120s
kubectl get pod audit-pod -n "$AUDIT" -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["status"]["phase"] == "Running", p["status"]
'

if kubectl run rogue-check --image=nginx:1.28 --privileged -n "$NS" --dry-run=server >/dev/null 2>&1; then
  echo "FAIL: a privileged pod was accepted in the restricted namespace" >&2
  exit 1
fi
if kubectl run priv-check --image=nginx:1.28 --privileged -n "$BASE" --dry-run=server >/dev/null 2>&1; then
  echo "FAIL: a privileged pod was accepted in the baseline namespace" >&2
  exit 1
fi

echo "PSS: labels, allowed pods, and expected rejections are compliant."
echo "The warning and audit log for the audit part still need to be observed manually."
