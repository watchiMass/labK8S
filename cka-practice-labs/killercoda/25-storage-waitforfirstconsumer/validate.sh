#!/usr/bin/env bash
set -euo pipefail

kubectl get storageclass cka25-local-storage -o json | python3 -c '
import json, sys
s = json.load(sys.stdin)
assert s["provisioner"] == "kubernetes.io/no-provisioner", s["provisioner"]
assert s["volumeBindingMode"] == "WaitForFirstConsumer", s["volumeBindingMode"]
'

kubectl get pv cka25-local-pv-1 -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)["spec"]
assert p["storageClassName"] == "cka25-local-storage", p["storageClassName"]
assert p["capacity"]["storage"] == "1Gi", p["capacity"]
assert p["accessModes"] == ["ReadWriteOnce"], p["accessModes"]
assert p["local"]["path"] == "/tmp/cka25-pv", p["local"]
assert p.get("nodeAffinity"), p.get("nodeAffinity")
'

kubectl get pvc local-pvc -n exercise-25 -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["spec"]["storageClassName"] == "cka25-local-storage", p["spec"]["storageClassName"]
assert p["spec"]["accessModes"] == ["ReadWriteOnce"], p["spec"]["accessModes"]
assert p["status"]["phase"] == "Bound", p["status"]
'

kubectl wait --for=condition=Ready pod/storage-consumer -n exercise-25 --timeout=90s
[[ "$(kubectl exec storage-consumer -n exercise-25 -- cat /data/test.txt)" == "test data" ]] || { echo "test.txt is missing or its content differs from 'test data'" >&2; exit 1; }
echo "WaitForFirstConsumer StorageClass, local PV, and Bound PVC are compliant; data persisted."
