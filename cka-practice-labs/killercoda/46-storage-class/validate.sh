#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl get storageclass local-storage -o json | python3 -c 'import json,sys; s=json.load(sys.stdin); assert s["provisioner"]=="rancher.io/local-path" and s["volumeBindingMode"]=="WaitForFirstConsumer" and s["metadata"].get("annotations",{}).get("storageclass.kubernetes.io/is-default-class")=="true"'
test "$(kubectl get storageclass -o json | python3 -c 'import json,sys; print(sum(x.get("metadata",{}).get("annotations",{}).get("storageclass.kubernetes.io/is-default-class")=="true" for x in json.load(sys.stdin)["items"]))')" -eq 1
