#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-12

check "Namespace $NS exists" kubectl get namespace "$NS"

pv_capacity=$(kubectl get pv my-pv -o jsonpath='{.spec.capacity.storage}' 2>/dev/null || true)
check_eq "PersistentVolume my-pv has a 1Gi capacity" "$pv_capacity" "1Gi"

pv_mode=$(kubectl get pv my-pv -o jsonpath='{.spec.accessModes[0]}' 2>/dev/null || true)
check_eq "PersistentVolume my-pv uses ReadWriteOnce" "$pv_mode" "ReadWriteOnce"

pv_class=$(kubectl get pv my-pv -o jsonpath='{.spec.storageClassName}' 2>/dev/null || true)
check_eq "PersistentVolume my-pv uses StorageClass manual" "$pv_class" "manual"

pv_reclaim=$(kubectl get pv my-pv -o jsonpath='{.spec.persistentVolumeReclaimPolicy}' 2>/dev/null || true)
check_eq "PersistentVolume my-pv uses the Retain policy" "$pv_reclaim" "Retain"

pv_path=$(kubectl get pv my-pv -o jsonpath='{.spec.hostPath.path}' 2>/dev/null || true)
check_eq "PersistentVolume my-pv uses hostPath /data/exercise-12" "$pv_path" "/data/exercise-12"

pv_type=$(kubectl get pv my-pv -o jsonpath='{.spec.hostPath.type}' 2>/dev/null || true)
check_eq "PersistentVolume my-pv uses hostPath type DirectoryOrCreate" "$pv_type" "DirectoryOrCreate"

pvc_phase=$(kubectl get pvc my-pvc -n "$NS" -o jsonpath='{.status.phase}' 2>/dev/null || true)
pv_phase=$(kubectl get pv my-pv -o jsonpath='{.status.phase}' 2>/dev/null || true)

if [[ "$pvc_phase" == Bound ]]; then
  pvc_size=$(kubectl get pvc my-pvc -n "$NS" -o jsonpath='{.spec.resources.requests.storage}' 2>/dev/null || true)
  check_eq "PersistentVolumeClaim my-pvc requests 500Mi" "$pvc_size" "500Mi"

  pvc_mode=$(kubectl get pvc my-pvc -n "$NS" -o jsonpath='{.spec.accessModes[0]}' 2>/dev/null || true)
  check_eq "PersistentVolumeClaim my-pvc uses ReadWriteOnce" "$pvc_mode" "ReadWriteOnce"

  pvc_class=$(kubectl get pvc my-pvc -n "$NS" -o jsonpath='{.spec.storageClassName}' 2>/dev/null || true)
  check_eq "PersistentVolumeClaim my-pvc uses StorageClass manual" "$pvc_class" "manual"

  check_eq "PersistentVolumeClaim my-pvc is Bound" "$pvc_phase" "Bound"
  check "Pod storage-consumer is Ready" kubectl wait --for=condition=Ready pod/storage-consumer -n "$NS" --timeout=90s

  mount_path=$(kubectl get pod storage-consumer -n "$NS" \
    -o jsonpath='{.spec.containers[0].volumeMounts[?(@.mountPath=="/data")].mountPath}' 2>/dev/null || true)
  check_eq "Pod storage-consumer mounts a volume at /data" "$mount_path" "/data"

  check "Pod storage-consumer has a non-empty /data/test.txt" \
    kubectl exec storage-consumer -n "$NS" -- test -s /data/test.txt
elif [[ -z "$pvc_phase" && "$pv_phase" == Released ]]; then
  check_eq "PersistentVolume my-pv is Released after the PVC deletion" "$pv_phase" "Released"
else
  fail "PVC my-pvc is Bound, or deleted with PV my-pv Released" \
    "PVC Bound, or no PVC and PV Released" \
    "PVC=${pvc_phase:-<none>}, PV=${pv_phase:-<none>}"
fi

summary
