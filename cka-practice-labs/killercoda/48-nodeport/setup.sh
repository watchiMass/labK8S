#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-48-nodeport-setup
kubectl cluster-info >/dev/null
if kubectl get namespace relative >/dev/null 2>&1 || [[ -e "$MARKER" ]]; then
  echo "Namespace relative or setup marker already exists; refusing to overwrite." >&2
  exit 1
fi
touch "$MARKER"

kubectl create namespace relative
kubectl -n relative create deployment nodeport-deployment \
  --image=nginx --replicas=2

# Step 3: Expose deployment via NodePort
echo "Deployment 'nodeport-deployment' created in namespace 'relative'."
echo "Task: expose it via NodePort using a Service."
