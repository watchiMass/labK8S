#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-39-priorityclass-setup
kubectl cluster-info >/dev/null
if kubectl get namespace priority >/dev/null 2>&1 || kubectl get priorityclass user-critical >/dev/null 2>&1 || kubectl get priorityclass high-priority >/dev/null 2>&1 || [[ -e "$MARKER" ]]; then
  echo "Namespace or PriorityClass already exists; refusing to overwrite." >&2
  exit 1
fi
touch "$MARKER"

echo "Creating namespace: priority"
kubectl create namespace priority

echo "Creating user-defined PriorityClass: user-critical"
cat <<EOF | kubectl apply -f -
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: user-critical
value: 1000000000
globalDefault: false
description: "Highest user-defined priority class"
EOF

echo "Creating deployment: busybox-logger in 'priority' namespace"
cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: busybox-logger
  namespace: priority
spec:
  replicas: 1
  selector:
    matchLabels:
      app: busybox-logger
  template:
    metadata:
      labels:
        app: busybox-logger
    spec:
      containers:
      - name: busybox
        image: busybox
        command: ["sh", "-c", "while true; do echo 'logging...'; sleep 5; done"]
EOF

echo "✅ Lab setup complete!"
