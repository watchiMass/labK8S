#!/usr/bin/env bash
# Prepares the scenario for the "Load balancer" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_kubectl
need_cmd curl

NS=cka-n08

info "Resetting namespace $NS..."
delete_namespaces "$NS"

info "Ensuring MetalLB is installed..."
ensure_metallb

info "Removing any leftover lab-pool and lab-l2 objects..."
kubectl -n metallb-system delete ipaddresspool lab-pool --ignore-not-found >/dev/null 2>&1 || true
kubectl -n metallb-system delete l2advertisement lab-l2 --ignore-not-found >/dev/null 2>&1 || true

info "Waiting for MetalLB to be ready..."
kubectl -n metallb-system wait --for=condition=Available \
  deployment/controller --timeout=300s >/dev/null \
  || die "MetalLB controller did not become Available."
kubectl -n metallb-system rollout status ds/speaker --timeout=180s >/dev/null 2>&1 \
  || warn "MetalLB speaker is not fully Ready yet; L2 advertisement may take a moment."

CP=$(controlplane_node)
if [[ -n "$CP" ]]; then
  CP_IP=$(node_internal_ip "$CP")
  if [[ -n "$CP_IP" && "$CP_IP" != 192.168.56.* ]]; then
    warn "Control-plane InternalIP $CP_IP is outside 192.168.56.0/24; the MetalLB L2 pool may be unreachable."
  fi
fi

kubectl create namespace "$NS" >/dev/null

info "Creating Deployment web (2 replicas) and Service web..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: cka-n08
  labels:
    app: web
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
          image: nginx:1.27-alpine
          ports:
            - name: http
              containerPort: 80
          readinessProbe:
            httpGet:
              path: /
              port: http
            periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: cka-n08
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
YAML

info "Waiting for Deployment web to become ready (image pull may take a while)..."
wait_deployment "$NS" web 300 \
  || die "Deployment web did not become ready. Check image pulls with: kubectl -n $NS get pods"

info "Scenario ready. Work in namespace $NS and in namespace metallb-system."
