#!/usr/bin/env bash
# Prepares the scenario for the "TLS and isolation" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd openssl "Install the openssl package."
need_cmd timeout

NS=cka-n11

ensure_ingress_nginx

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Creating the web Deployment, its Service and the client Pod..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: cka-n11
  labels:
    app: web
spec:
  replicas: 1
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
          image: hashicorp/http-echo:1.0
          args:
            - "-listen=:5678"
            - "-text=web"
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: cka-n11
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: cka-n11
  labels:
    app: client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Generating a self-signed certificate for secure.example.com..."
openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout "$SCRIPT_DIR/tls.key" \
  -out "$SCRIPT_DIR/tls.crt" \
  -subj "/CN=secure.example.com" \
  -addext "subjectAltName=DNS:secure.example.com" >/dev/null 2>&1 \
  || die "Could not generate the self-signed certificate with openssl."
chmod 600 "$SCRIPT_DIR/tls.key"

info "Recording the ingress-nginx HTTPS NodePort and a node IP..."
https_port=$(kubectl -n ingress-nginx get service ingress-nginx-controller \
  -o jsonpath='{.spec.ports[?(@.name=="https")].nodePort}' 2>/dev/null || true)
[[ -n "$https_port" ]] || die "Could not find the ingress-nginx HTTPS NodePort."
printf '%s\n' "$https_port" > "$SCRIPT_DIR/https-nodeport.txt"

node_name=$(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
  | awk '$2 == "True" {print $1; exit}')
[[ -n "$node_name" ]] || die "No Ready node found."
node_ip=$(node_internal_ip "$node_name")
[[ -n "$node_ip" ]] || die "Could not read the InternalIP of node $node_name."
printf '%s\n' "$node_ip" > "$SCRIPT_DIR/nodeip.txt"

info "Waiting for the web Deployment (image pull may take a while)..."
wait_deployment "$NS" web 240 \
  || die "Deployment web did not become ready. Check image pulls with: kubectl -n $NS get pods"

kubectl -n "$NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

info "Checking the direct path from client to the web Service..."
if timeout 20 kubectl -n "$NS" exec client -- \
    wget -q -O - -T 5 "http://web.$NS.svc.cluster.local/" >/dev/null 2>&1; then
  info "Confirmed: client can reach the web Service directly."
else
  warn "client cannot reach the web Service yet; check the web Deployment and Service."
fi

info "Scenario ready. HTTPS NodePort: $https_port on node IP $node_ip."
info "Certificate files: $SCRIPT_DIR/tls.crt and $SCRIPT_DIR/tls.key."
