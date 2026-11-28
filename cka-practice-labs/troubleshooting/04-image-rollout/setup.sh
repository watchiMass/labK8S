#!/usr/bin/env bash
# Prepares the scenario for the "Catalog rollout blocked" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t04

info "Resetting namespace $NS..."
delete_namespaces "$NS"

kubectl create namespace "$NS" >/dev/null

info "Creating Deployment catalog with a non-existent image tag..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: catalog
  namespace: cka-t04
  labels:
    app: catalog
spec:
  replicas: 2
  selector:
    matchLabels:
      app: catalog
  template:
    metadata:
      labels:
        app: catalog
    spec:
      containers:
        - name: catalog
          image: nginx:1.27.9-alpine
          ports:
            - name: http
              containerPort: 80
YAML

pulling_failed() {
  local reasons
  reasons=$(kubectl -n "$NS" get pods -l app=catalog \
    -o jsonpath='{range .items[*]}{range .status.containerStatuses[*]}{.state.waiting.reason}{" "}{end}{end}' 2>/dev/null || true)
  [[ "$reasons" == *ImagePullBackOff* || "$reasons" == *ErrImagePull* ]]
}

info "Waiting up to 90s for the image pull to fail..."
if ! wait_until 90 pulling_failed; then
  warn "Tag nginx:1.27.9-alpine did not fail; trying nginx:1.27.99-alpine."
  kubectl -n "$NS" set image deployment/catalog catalog=nginx:1.27.99-alpine >/dev/null \
    || die "Could not update the catalog image."
  kubectl -n "$NS" delete pods -l app=catalog --ignore-not-found --wait=true --timeout=60s \
    >/dev/null 2>&1 || true
  wait_until 90 pulling_failed \
    || die "Could not provoke an image pull failure with the fallback tag."
fi

info "Scenario ready. Work in namespace $NS."
