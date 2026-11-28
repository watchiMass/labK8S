#!/usr/bin/env bash
# Prepares the scenario for the "Kustomize production overlay" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a08
BASE_DIR="$SCRIPT_DIR/base"
OVERLAY_DIR="$SCRIPT_DIR/overlays/prod"

# Re-runnable: remove the namespace and the generated tree before rebuilding.
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

rm -rf "$SCRIPT_DIR/base" "$SCRIPT_DIR/overlays"
mkdir -p "$BASE_DIR" "$OVERLAY_DIR"

info "Generating the Kustomize base in $BASE_DIR..."
cat > "$BASE_DIR/kustomization.yaml" <<'YAML'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - deployment.yaml
  - service.yaml
YAML

cat > "$BASE_DIR/deployment.yaml" <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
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
          image: nginx:1.25-alpine
          ports:
            - name: http
              containerPort: 80
YAML

cat > "$BASE_DIR/service.yaml" <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: web
  labels:
    app: web
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
YAML

info "Generating the incomplete prod overlay in $OVERLAY_DIR..."
cat > "$OVERLAY_DIR/kustomization.yaml" <<'YAML'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../../base
namespace: cka-a08
YAML

info "Scenario ready. Base: $BASE_DIR; overlay to complete: $OVERLAY_DIR."
