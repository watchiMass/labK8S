#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

METRICS_MANIFEST=https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.7.2/components.yaml
LAB_MARKER=${STATE_DIR}/cka-prep-37-hpa-setup
METRICS_MARKER=${STATE_DIR}/cka-prep-37-metrics-server-created
kubectl cluster-info >/dev/null
if kubectl get namespace autoscale >/dev/null 2>&1 || [[ -e "$LAB_MARKER" || -e "$METRICS_MARKER" ]]; then
  echo "Namespace autoscale or setup marker already exists; refusing to overwrite." >&2
  exit 1
fi
touch "$LAB_MARKER"

echo "🔹 Creating namespace..."
kubectl create namespace autoscale

echo "🔹 Deploying metrics-server (required for HPA)..."
if kubectl get deployment metrics-server -n kube-system >/dev/null 2>&1; then
  echo "Using the existing metrics-server without modifying it."
  kubectl rollout status deployment metrics-server -n kube-system --timeout=120s
else
  touch "$METRICS_MARKER"
  kubectl apply -f "$METRICS_MANIFEST"
  kubectl patch deployment metrics-server -n kube-system \
    --type='json' -p='[{"op": "add", "path": "/spec/template/spec/containers/0/args/-", "value": "--kubelet-insecure-tls"}]'
  kubectl rollout status deployment metrics-server -n kube-system --timeout=120s
fi

echo "🔹 Creating Apache deployment..."
kubectl apply -n autoscale -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: apache-deployment
  namespace: autoscale
spec:
  replicas: 1
  selector:
    matchLabels:
      app: apache
  template:
    metadata:
      labels:
        app: apache
    spec:
      containers:
      - name: apache
        image: httpd
        ports:
        - containerPort: 80
        resources:
          requests:
            cpu: 100m
          limits:
            cpu: 200m
EOF

echo "🔹 Exposing Apache deployment internally..."
kubectl expose deployment apache-deployment -n autoscale --port=80 --target-port=80

echo "✅ HPA lab setup complete."
echo "   - Namespace: autoscale"
echo "   - Deployment: apache-deployment"
echo "   - Service: apache-deployment"
echo "You can now create your HPA resource."
