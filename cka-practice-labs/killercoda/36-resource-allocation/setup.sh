#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"
# Create a WordPress deployment with 3 replicas and an init container

MARKER=${STATE_DIR}/cka-prep-36-resource-allocation-setup
kubectl cluster-info >/dev/null
if kubectl get deployment wordpress-resources >/dev/null 2>&1 || [[ -e "$MARKER" ]]; then
  echo "Deployment wordpress-resources or setup marker already exists; refusing to overwrite." >&2
  exit 1
fi
touch "$MARKER"

cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: wordpress-resources
spec:
  replicas: 3
  selector:
    matchLabels:
      app: wordpress-resources
  template:
    metadata:
      labels:
        app: wordpress-resources
    spec:
      initContainers:
      - name: init-setup
        image: busybox
        command: ["sh", "-c", "echo 'Preparing environment...' && sleep 5"]
      containers:
      - name: wordpress
        image: wordpress:6.2-apache
        ports:
        - containerPort: 80
EOF
