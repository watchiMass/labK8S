#!/usr/bin/env bash
# Prepares the scenario for the "Ingress routing" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n04
NODEPORT_FILE="$SCRIPT_DIR/nodeport.txt"
NODEIP_FILE="$SCRIPT_DIR/nodeip.txt"

info "Ensuring ingress-nginx is installed..."
ensure_ingress_nginx

info "Waiting for the ingress-nginx controller to become Ready..."
kubectl -n ingress-nginx rollout status deployment/ingress-nginx-controller \
  --timeout=180s >/dev/null \
  || die "The ingress-nginx controller did not become ready."

info "Discovering the ingress-nginx HTTP NodePort..."
node_port=""
for _ in $(seq 1 15); do
  node_port=$(kubectl -n ingress-nginx get service ingress-nginx-controller \
    -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}' 2>/dev/null || true)
  if [[ -z "$node_port" ]]; then
    node_port=$(kubectl -n ingress-nginx get service ingress-nginx-controller \
      -o jsonpath='{.spec.ports[?(@.port==80)].nodePort}' 2>/dev/null || true)
  fi
  [[ -n "$node_port" ]] && break
  sleep 2
done
[[ -n "$node_port" ]] || die "Could not discover the ingress-nginx HTTP NodePort."
printf '%s\n' "$node_port" > "$NODEPORT_FILE"

info "Discovering a node IP..."
node=$(controlplane_node)
if [[ -z "$node" ]]; then
  node=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
fi
[[ -n "$node" ]] || die "No node found in the cluster."

node_ip=$(node_internal_ip "$node")
if [[ -z "$node_ip" ]]; then
  node_ip=$(kubectl get node "$node" \
    -o jsonpath='{.status.addresses[?(@.type=="ExternalIP")].address}' 2>/dev/null || true)
fi
[[ -n "$node_ip" ]] || die "Could not determine the IP of node $node."
printf '%s\n' "$node_ip" > "$NODEIP_FILE"

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Creating the app-a/app-b Deployments, Services and the client Pod..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app-a
  namespace: cka-n04
  labels:
    app: app-a
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app-a
  template:
    metadata:
      labels:
        app: app-a
    spec:
      containers:
        - name: app-a
          image: hashicorp/http-echo:1.0
          args:
            - "-listen=:5678"
            - "-text=app-a"
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: app-a
  namespace: cka-n04
spec:
  type: ClusterIP
  selector:
    app: app-a
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app-b
  namespace: cka-n04
  labels:
    app: app-b
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app-b
  template:
    metadata:
      labels:
        app: app-b
    spec:
      containers:
        - name: app-b
          image: hashicorp/http-echo:1.0
          args:
            - "-listen=:5678"
            - "-text=app-b"
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: app-b
  namespace: cka-n04
spec:
  type: ClusterIP
  selector:
    app: app-b
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: cka-n04
  labels:
    app: client
spec:
  containers:
    - name: client
      image: curlimages/curl:8.10.1
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the app-a/app-b Deployments and Pod client (image pull may take a while)..."
wait_deployment "$NS" app-a 240 \
  || die "Deployment app-a did not become ready. Check image pulls with: kubectl -n $NS get pods"
wait_deployment "$NS" app-b 240 \
  || die "Deployment app-b did not become ready. Check image pulls with: kubectl -n $NS get pods"

kubectl -n "$NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

info "Scenario ready. Work in namespace $NS."
info "Ingress HTTP NodePort: $node_port (saved in $NODEPORT_FILE)"
info "Node IP: $node_ip (saved in $NODEIP_FILE)"
