#!/usr/bin/env bash
# Prepares the scenario for the "Gateway route" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n07

info "Ensuring the Gateway API CRDs are installed..."
ensure_gateway_api

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Creating the stable/canary workloads, their Services and Gateway edge..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: stable
  namespace: cka-n07
  labels:
    app: stable
spec:
  replicas: 1
  selector:
    matchLabels:
      app: stable
  template:
    metadata:
      labels:
        app: stable
    spec:
      containers:
        - name: stable
          image: hashicorp/http-echo:1.0
          args:
            - "-listen=:5678"
            - "-text=stable"
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: stable
  namespace: cka-n07
spec:
  type: ClusterIP
  selector:
    app: stable
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: canary
  namespace: cka-n07
  labels:
    app: canary
spec:
  replicas: 1
  selector:
    matchLabels:
      app: canary
  template:
    metadata:
      labels:
        app: canary
    spec:
      containers:
        - name: canary
          image: hashicorp/http-echo:1.0
          args:
            - "-listen=:5678"
            - "-text=canary"
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: canary
  namespace: cka-n07
spec:
  type: ClusterIP
  selector:
    app: canary
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: edge
  namespace: cka-n07
spec:
  gatewayClassName: example
  listeners:
    - name: http
      protocol: HTTP
      port: 80
YAML

info "Waiting for the stable and canary Deployments (image pull may take a while)..."
wait_deployment "$NS" stable 240 \
  || die "Deployment stable did not become ready. Check image pulls with: kubectl -n $NS get pods"
wait_deployment "$NS" canary 240 \
  || die "Deployment canary did not become ready. Check image pulls with: kubectl -n $NS get pods"

info "Scenario ready. Work in namespace $NS."
info "Gateway edge has listener http on port 80; no controller is installed."
