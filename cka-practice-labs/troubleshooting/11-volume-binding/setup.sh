#!/usr/bin/env bash
# Prepares the scenario for the "Volume binding" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_root_or_sudo

NS=cka-t11
PV=data-pv
DATA_DIR=/mnt/cka-t11
NODE_FILE="$SCRIPT_DIR/node.txt"

is_local_node() {
  local node="$1"
  [[ "$node" == "$(hostname)" || "$node" == "$(hostname -s 2>/dev/null || true)" ]]
}

info "Resetting namespace $NS and PV $PV..."
delete_namespaces "$NS"
kubectl delete pv "$PV" --ignore-not-found --wait=true --timeout=120s >/dev/null 2>&1 || true
if kubectl get pv "$PV" >/dev/null 2>&1; then
  die "Existing PV $PV could not be removed (it may still be bound to a claim)."
fi

# Pick a worker when the lab has one; otherwise fall back to the control-plane
# node (single-node environment).
NODE=$(first_worker)
if [[ -z "$NODE" ]]; then
  NODE=$(controlplane_node)
fi
[[ -n "$NODE" ]] || die "No Kubernetes node found."
printf '%s\n' "$NODE" > "$NODE_FILE"
info "Target node: $NODE (recorded in $NODE_FILE)"

info "Preparing the local volume directory $DATA_DIR..."
if is_local_node "$NODE"; then
  $SUDO mkdir -p "$DATA_DIR"
else
  ssh "$NODE" "sudo mkdir -p '$DATA_DIR'" \
    || die "Could not create $DATA_DIR on $NODE (SSH and passwordless sudo are required)."
fi

info "Creating PersistentVolume $PV, PVC data and Deployment writer..."
kubectl create namespace "$NS" >/dev/null
cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: v1
kind: PersistentVolume
metadata:
  name: $PV
spec:
  capacity:
    storage: 1Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  volumeMode: Filesystem
  local:
    path: $DATA_DIR
  nodeAffinity:
    required:
      nodeSelectorTerms:
        - matchExpressions:
            - key: kubernetes.io/hostname
              operator: In
              values:
                - $NODE
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data
  namespace: $NS
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: manual
  resources:
    requests:
      storage: 2Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: writer
  namespace: $NS
  labels:
    app: writer
spec:
  replicas: 1
  selector:
    matchLabels:
      app: writer
  template:
    metadata:
      labels:
        app: writer
    spec:
      nodeSelector:
        disk: ssd
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
      containers:
        - name: writer
          image: busybox:1.36
          command: ["sh", "-c", "echo ready > /data/ready; sleep 3600"]
          volumeMounts:
            - name: data
              mountPath: /data
      volumes:
        - name: data
          persistentVolumeClaim:
            claimName: data
YAML

info "Waiting for PVC data and the writer Pod to settle in Pending state..."
pvc_phase=""
pod_phase=""
for _ in $(seq 1 30); do
  pvc_phase=$(kubectl -n "$NS" get pvc data \
    -o jsonpath='{.status.phase}' 2>/dev/null || true)
  pod_phase=$(kubectl -n "$NS" get pods -l app=writer \
    -o jsonpath='{.items[0].status.phase}' 2>/dev/null || true)
  if [[ "$pvc_phase" == "Pending" && "$pod_phase" == "Pending" ]]; then
    break
  fi
  sleep 2
done

[[ "$pvc_phase" == "Pending" ]] \
  || die "PVC data should be Pending at this point (got '$pvc_phase')."
[[ "$pod_phase" == "Pending" ]] \
  || die "writer Pod should be Pending at this point (got '$pod_phase')."

info "Scenario ready. Target node: $NODE (see node.txt). Work in namespace $NS."
