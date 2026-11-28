#!/usr/bin/env bash
set -euo pipefail

NAMESPACE=exercise-30
kubectl cluster-info >/dev/null
if kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
  echo "Namespace $NAMESPACE already exists; clean it up or choose a disposable cluster." >&2
  exit 1
fi

CERT_DIR="$(mktemp -d)"
trap 'rm -rf "$CERT_DIR"' EXIT

openssl req -x509 -nodes -days 2 -newkey rsa:2048 \
  -keyout "$CERT_DIR/tls.key" \
  -out "$CERT_DIR/tls.crt" \
  -subj "/CN=tls.exercise-30.svc" >/dev/null 2>&1

cat > "$CERT_DIR/nginx.conf" <<'EOF'
events {}
http {
  server {
    listen 443 ssl;
    ssl_certificate /etc/nginx/tls/tls.crt;
    ssl_certificate_key /etc/nginx/tls/tls.key;
    ssl_protocols TLSv1.3;
    location / {
      return 200 "TLS configuration exercise\n";
    }
  }
}
EOF

kubectl create namespace "$NAMESPACE"
kubectl create secret tls tls-secret -n "$NAMESPACE" \
  --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key"
kubectl create configmap tls-config -n "$NAMESPACE" \
  --from-file=nginx.conf="$CERT_DIR/nginx.conf"

cat <<'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: tls-web
  namespace: exercise-30
spec:
  replicas: 1
  selector:
    matchLabels:
      app: tls-web
  template:
    metadata:
      labels:
        app: tls-web
    spec:
      containers:
      - name: nginx
        image: nginx:1.28
        ports:
        - name: https
          containerPort: 443
        volumeMounts:
        - name: config
          mountPath: /etc/nginx/nginx.conf
          subPath: nginx.conf
        - name: tls
          mountPath: /etc/nginx/tls
          readOnly: true
      volumes:
      - name: config
        configMap:
          name: tls-config
      - name: tls
        secret:
          secretName: tls-secret
---
apiVersion: v1
kind: Service
metadata:
  name: tls-service
  namespace: exercise-30
spec:
  selector:
    app: tls-web
  ports:
  - name: https
    port: 443
    targetPort: 443
EOF

kubectl rollout status deployment/tls-web -n "$NAMESPACE" --timeout=120s
echo "Lab ready: nginx accepts TLS 1.3 only. Modify tls-config to add TLS 1.2."
