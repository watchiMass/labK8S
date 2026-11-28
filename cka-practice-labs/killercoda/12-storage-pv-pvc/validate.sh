#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

phase="$(kubectl get pvc my-pvc -n exercise-12 -o jsonpath='{.status.phase}' 2>/dev/null || true)"
if [[ "$phase" == Bound ]]; then
  kubectl wait --for=condition=Ready pod/storage-consumer -n exercise-12 --timeout=90s
  kubectl exec storage-consumer -n exercise-12 -- test -s /data/test.txt
elif [[ -z "$phase" ]] && [[ "$(kubectl get pv my-pv -o jsonpath='{.status.phase}' 2>/dev/null || true)" == Released ]]; then
  echo "PVC deleted and PV in Released state."
else
  echo "Unexpected PVC/PV state: PVC=$phase" >&2
  exit 1
fi
