#!/usr/bin/env bash
# Prepares the scenario for the "Orders API restart loop" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t03

info "Resetting namespace $NS..."
delete_namespaces "$NS"

kubectl create namespace "$NS" >/dev/null

info "Creating ConfigMap orders-config and Deployment orders-api..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: v1
kind: ConfigMap
metadata:
  name: orders-config
  namespace: cka-t03
data:
  application.conf: |
    mode=production
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
  namespace: cka-t03
  labels:
    app: orders-api
spec:
  replicas: 1
  selector:
    matchLabels:
      app: orders-api
  template:
    metadata:
      labels:
        app: orders-api
    spec:
      containers:
        - name: orders-api
          image: busybox:1.36
          command:
            - sh
            - -c
            - |
              test -f /etc/orders/app.conf || { echo "ERROR: /etc/orders/app.conf is missing"; exit 1; }
              echo "orders-api started"
              exec sleep 3600
          volumeMounts:
            - name: config
              mountPath: /etc/orders
      volumes:
        - name: config
          configMap:
            name: orders-config
YAML

info "Waiting until the orders-api Pod starts restarting..."
pod_is_restarting() {
  local restarts
  restarts=$(kubectl -n "$NS" get pods -l app=orders-api \
    -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null || true)
  [[ -n "$restarts" && "$restarts" -ge 1 ]]
}
wait_until 120 pod_is_restarting \
  || die "The orders-api Pod did not enter a restart loop."

info "Scenario ready. Work in namespace $NS."
