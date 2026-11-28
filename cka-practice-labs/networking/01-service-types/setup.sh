#!/usr/bin/env bash
# Prepares the scenario for the "Service types" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n01

info "Resetting namespace $NS..."
delete_namespaces "$NS"

kubectl create namespace "$NS" >/dev/null

info "Creating the web Deployment and the two client Pods..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: cka-n01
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
kind: Pod
metadata:
  name: client
  namespace: cka-n01
  labels:
    app: client
spec:
  containers:
    - name: client
      image: curlimages/curl:8.10.1
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: dns-client
  namespace: cka-n01
  labels:
    app: dns-client
spec:
  containers:
    - name: dns-client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the web Deployment to become ready (image pull may take a while)..."
wait_deployment "$NS" web 240 \
  || die "Deployment web did not become ready. Check image pulls with: kubectl -n $NS get pods"

kubectl -n "$NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."
kubectl -n "$NS" wait --for=condition=Ready pod/dns-client --timeout=180s >/dev/null \
  || die "Pod dns-client did not become ready."

if kubectl -n "$NS" get service web-cluster >/dev/null 2>&1; then
  die "Service web-cluster already exists; the scenario was not reset cleanly."
fi

info "Scenario ready. Work in namespace $NS."
info "No Service exists yet; create web-cluster, web-node and web-headless."
