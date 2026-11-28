#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

NAMESPACE=nginx-static
HOSTS_BACKUP=${STATE_DIR}/cka-prep-49-hosts.bak
MARKER=${STATE_DIR}/cka-prep-49-tls-setup
kubectl cluster-info >/dev/null
if kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
  echo "Namespace $NAMESPACE already exists; use a disposable cluster or clean it up." >&2
  exit 1
fi
if [[ -e "$HOSTS_BACKUP" || -e "$MARKER" ]]; then
  echo "Backup or setup marker already present; run reset.sh before starting over." >&2
  exit 1
fi
touch "$MARKER"
sudo cp /etc/hosts "$HOSTS_BACKUP"

CERT_DIR="$(mktemp -d)"
trap 'rm -rf "$CERT_DIR"' EXIT

kubectl create namespace "$NAMESPACE"
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout "$CERT_DIR/tls.key" -out "$CERT_DIR/tls.crt" \
  -subj "/CN=ckaquestion.k8s.local"
kubectl -n "$NAMESPACE" create secret tls nginx-tls \
  --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key"

cat <<'EOF' | kubectl -n nginx-static apply -f -
apiVersion: v1
kind: ConfigMap
metadata:
  name: nginx-config
data:
  nginx.conf: |
    events {}
    http {
      server {
        listen 443 ssl;
        ssl_certificate /etc/nginx/tls/tls.crt;
        ssl_certificate_key /etc/nginx/tls/tls.key;
        ssl_protocols TLSv1.2 TLSv1.3;
        location / {
          return 200 "Hello TLS\n";
        }
      }
    }
EOF

cat <<'EOF' | kubectl -n nginx-static apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx-static
spec:
  replicas: 1
  selector:
    matchLabels:
      app: nginx-static
  template:
    metadata:
      labels:
        app: nginx-static
    spec:
      containers:
      - name: nginx
        image: nginx:latest
        volumeMounts:
        - name: config
          mountPath: /etc/nginx/nginx.conf
          subPath: nginx.conf
        - name: tls
          mountPath: /etc/nginx/tls
      volumes:
      - name: config
        configMap:
          name: nginx-config
      - name: tls
        secret:
          secretName: nginx-tls
EOF

kubectl -n nginx-static expose deployment nginx-static \
  --port=443 --target-port=443 --name=nginx-service
kubectl rollout status deployment/nginx-static -n nginx-static --timeout=120s

echo "nginx TLS lab setup complete."
