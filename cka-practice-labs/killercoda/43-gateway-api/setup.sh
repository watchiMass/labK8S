#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"
MARKER=${STATE_DIR}/cka-prep-43-gateway-api-setup
MOCK_CLASS_MARKER=${STATE_DIR}/cka-prep-43-gatewayclass-mock
kubectl cluster-info >/dev/null
if [[ -f "$MARKER" ]]; then
  echo "This lab seems already prepared; run reset.sh before starting over." >&2
  exit 1
fi

echo "🚀 Setting up Kubernetes Gateway API migration lab..."

# 1. Install Gateway API CRDs (official source)
echo "📦 Installing Gateway API CRDs..."
CRD_VERSION="v1.5.0"
if kubectl get crd gateways.gateway.networking.k8s.io >/dev/null 2>&1; then
  echo "Gateway API CRDs already installed; reusing them."
else
  kubectl apply -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/$CRD_VERSION/standard-install.yaml" >/dev/null
  kubectl wait --for=condition=Established --timeout=90s \
    crd/gatewayclasses.gateway.networking.k8s.io \
    crd/gateways.gateway.networking.k8s.io \
    crd/httproutes.gateway.networking.k8s.io
fi

for resource in deployment/web-deployment service/web-service ingress/web secret/web-tls; do
  if kubectl get "$resource" >/dev/null 2>&1; then
    echo "$resource already exists; setup.sh refuses to overwrite it." >&2
    exit 1
  fi
done
touch "$MARKER"

# 2. Deploy a simple nginx web app
cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-deployment
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
      - name: web
        image: nginx
        ports:
        - containerPort: 80
EOF

# 3. Create a service for the web app
cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Service
metadata:
  name: web-service
spec:
  selector:
    app: web
  ports:
  - name: http
    port: 80
    targetPort: 80
EOF

# 4. Create a self-signed TLS certificate and secret
echo "🔐 Creating TLS certificate..."
CERT_DIR="$(mktemp -d)"
trap 'rm -rf "$CERT_DIR"' EXIT
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout "$CERT_DIR/tls.key" -out "$CERT_DIR/tls.crt" \
  -subj "/CN=gateway.web.k8s.local/O=web" >/dev/null 2>&1

kubectl create secret tls web-tls --cert="$CERT_DIR/tls.crt" --key="$CERT_DIR/tls.key" >/dev/null

# 5. Create an existing Ingress resource (to migrate from)
cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /
spec:
  tls:
  - hosts:
    - gateway.web.k8s.local
    secretName: web-tls
  rules:
  - host: gateway.web.k8s.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web-service
            port:
              number: 80
EOF

# 6. Reuse an existing GatewayClass, or create a mock nginx controller
if kubectl get gatewayclass nginx-class >/dev/null 2>&1; then
  echo "GatewayClass nginx-class already exists; reusing it."
else
  cat <<EOF | kubectl apply -f -
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: nginx-class
spec:
  controllerName: example.net/nginx-gateway-controller
EOF
  touch "$MOCK_CLASS_MARKER"
fi

echo
echo "✅ Gateway API lab setup complete!"
echo
echo "Resources created:"
echo "  - Deployment: web-deployment"
echo "  - Service: web-service"
echo "  - Ingress: web"
echo "  - GatewayClass: nginx-class"
echo
echo "🎯 Next steps:"
echo "  1️⃣  Create a Gateway named web-gateway using hostname gateway.web.k8s.local and nginx-class."
echo "  2️⃣  Create a HTTPRoute named web-route referencing web-service."
echo "  3️⃣  Use 'kubectl get gatewayclass,gateway,httproute -A' to verify."
