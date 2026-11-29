#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

value=$(kubectl get storageclass cka25-local-storage -o jsonpath='{.provisioner}' 2>/dev/null || true)
check_eq "StorageClass cka25-local-storage uses kubernetes.io/no-provisioner" "$value" "kubernetes.io/no-provisioner"

value=$(kubectl get storageclass cka25-local-storage -o jsonpath='{.volumeBindingMode}' 2>/dev/null || true)
check_eq "StorageClass cka25-local-storage uses WaitForFirstConsumer" "$value" "WaitForFirstConsumer"

value=$(kubectl get pv cka25-local-pv-1 -o jsonpath='{.spec.storageClassName}' 2>/dev/null || true)
check_eq "PV cka25-local-pv-1 uses StorageClass cka25-local-storage" "$value" "cka25-local-storage"

value=$(kubectl get pv cka25-local-pv-1 -o jsonpath='{.spec.capacity.storage}' 2>/dev/null || true)
check_eq "PV cka25-local-pv-1 has capacity 1Gi" "$value" "1Gi"

value=$(kubectl get pv cka25-local-pv-1 -o jsonpath='{.spec.accessModes[*]}' 2>/dev/null || true)
check_eq "PV cka25-local-pv-1 uses access mode ReadWriteOnce" "$value" "ReadWriteOnce"

value=$(kubectl get pv cka25-local-pv-1 -o jsonpath='{.spec.local.path}' 2>/dev/null || true)
check_eq "PV cka25-local-pv-1 uses local path /tmp/cka25-pv" "$value" "/tmp/cka25-pv"

value=$(kubectl get pv cka25-local-pv-1 -o jsonpath='{.spec.nodeAffinity}' 2>/dev/null || true)
check "PV cka25-local-pv-1 defines nodeAffinity" test -n "$value"

value=$(kubectl -n exercise-25 get pvc local-pvc -o jsonpath='{.spec.storageClassName}' 2>/dev/null || true)
check_eq "PVC local-pvc uses StorageClass cka25-local-storage" "$value" "cka25-local-storage"

value=$(kubectl -n exercise-25 get pvc local-pvc -o jsonpath='{.spec.accessModes[*]}' 2>/dev/null || true)
check_eq "PVC local-pvc uses access mode ReadWriteOnce" "$value" "ReadWriteOnce"

value=$(kubectl -n exercise-25 get pvc local-pvc -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "PVC local-pvc is Bound" "$value" "Bound"

kubectl -n exercise-25 wait --for=condition=Ready pod/storage-consumer --timeout=90s >/dev/null 2>&1 || true
check "Pod storage-consumer is Ready" pod_ready exercise-25 storage-consumer

value=$(kubectl -n exercise-25 exec storage-consumer -- cat /data/test.txt 2>/dev/null || true)
check_eq "File /data/test.txt contains 'test data'" "$value" "test data"

summary
