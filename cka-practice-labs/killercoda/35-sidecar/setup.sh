#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-35-sidecar-setup
kubectl cluster-info >/dev/null
if kubectl get deployment wordpress >/dev/null 2>&1 || kubectl get service wordpress >/dev/null 2>&1 || [[ -e "$MARKER" ]]; then
  echo "Deployment/service wordpress or setup marker already exists; refusing to overwrite." >&2
  exit 1
fi
touch "$MARKER"

# Create WordPress deployment without log volume
cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: wordpress
  labels:
    app: wordpress
spec:
  replicas: 1
  selector:
    matchLabels:
      app: wordpress
  template:
    metadata:
      labels:
        app: wordpress
    spec:
      containers:
      - name: wordpress
        image: wordpress:php8.2-apache
        command: ["/bin/sh", "-c", "while true; do echo 'WordPress is running...' >> /var/log/wordpress.log; sleep 5; done"]
        volumeMounts:
        - name: wordpress-logs
          mountPath: /var/log
        ports:
        - containerPort: 80
      volumes:
      - name: wordpress-logs
        emptyDir: {}
EOF

cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Service
metadata:
  name: wordpress
spec:
  selector:
    app: wordpress
  ports:
  - port: 80
    targetPort: 80
EOF

echo
echo "✅ Lab setup complete!"
echo
echo "WordPress deployment created in the default namespace."
echo "Add a sidecar using the shared wordpress-logs volume."
