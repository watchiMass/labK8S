#!/usr/bin/env bash
# Prepares the scenario for the "Scoped RBAC for a developer" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a01

info "Resetting namespace $NS..."
delete_namespaces "$NS"

info "Creating namespace $NS with the application data..."
kubectl create namespace "$NS" >/dev/null

cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
  namespace: cka-a01
data:
  LOG_LEVEL: info
---
apiVersion: v1
kind: Secret
metadata:
  name: app-secret
  namespace: cka-a01
type: Opaque
stringData:
  password: s3cr3t
YAML

# Make sure the objects are visible before declaring the scenario ready.
kubectl -n "$NS" get configmap app-config >/dev/null
kubectl -n "$NS" get secret app-secret >/dev/null

info "Scenario ready. Work in namespace $NS."
info "User dev-alice has no permissions yet; grant only what the task requires."
