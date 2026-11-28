#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-44-ingress-setup
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
need_kubectl
ensure_ingress_nginx
if kubectl get namespace echo-sound >/dev/null 2>&1; then
  echo "Namespace echo-sound already exists; do not delete it when cleaning up the lab." >&2
  exit 1
fi
if [[ -e "$MARKER" ]]; then
  echo "Setup marker already exists; run reset.sh before restarting." >&2
  exit 1
fi
touch "$MARKER"

echo "Creating namespace: echo-sound"
kubectl create ns echo-sound
kubectl get ingressclass

echo "Deploying Echo Server in namespace: echo-sound"
cat <<EOF | kubectl -n echo-sound apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: echo
spec:
  replicas: 1
  selector:
    matchLabels:
      app: echo
  template:
    metadata:
      labels:
        app: echo
    spec:
      containers:
      - name: echo
        image: registry.k8s.io/echoserver:1.10
        ports:
        - containerPort: 8080
EOF

echo "✅ Echo server deployment created successfully!"
