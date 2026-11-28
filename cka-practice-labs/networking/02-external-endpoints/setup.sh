#!/usr/bin/env bash
# Prepares the scenario for the "External endpoints" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

EXT=cka-n02-ext
NS=cka-n02
TARGET_FILE="$SCRIPT_DIR/target-ip.txt"

info "Resetting namespaces $EXT and $NS..."
delete_namespaces "$EXT" "$NS"

kubectl create namespace "$EXT" >/dev/null
kubectl create namespace "$NS" >/dev/null

info "Creating the mock-external Deployment and the client Pod..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mock-external
  namespace: cka-n02-ext
  labels:
    app: mock-external
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mock-external
  template:
    metadata:
      labels:
        app: mock-external
    spec:
      containers:
        - name: mock-external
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
  namespace: cka-n02
  labels:
    app: client
spec:
  containers:
    - name: client
      image: curlimages/curl:8.10.1
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the mock-external Deployment (image pull may take a while)..."
wait_deployment "$EXT" mock-external 240 \
  || die "Deployment mock-external did not become ready. Check image pulls with: kubectl -n $EXT get pods"

kubectl -n "$NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

external_pod=$(kubectl -n "$EXT" get pods -l app=mock-external \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
[[ -n "$external_pod" ]] || die "Could not find the mock-external Pod."

target_ip=$(pod_ip "$EXT" "$external_pod")
[[ -n "$target_ip" ]] || die "Could not read the IP of Pod $external_pod."

printf '%s\n' "$target_ip" > "$TARGET_FILE"

info "External Pod IP recorded in $TARGET_FILE: $target_ip"
info "Scenario ready. Work in namespace $NS."
info "Expose $target_ip:80 through Service external-api."
