#!/usr/bin/env bash
# Prepares the scenario for the "Cluster DNS customization" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n03
BACKUP="$SCRIPT_DIR/coredns-corefile.orig"

wait_coredns_ready() {
  local timeout="$1"
  local end=$((SECONDS + timeout))
  local desired ready
  while (( SECONDS < end )); do
    desired=$(kubectl -n kube-system get deployment coredns \
      -o jsonpath='{.spec.replicas}' 2>/dev/null || echo 0)
    ready=$(kubectl -n kube-system get deployment coredns \
      -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)
    if [[ "${ready:-0}" -gt 0 && "${ready:-0}" -ge "${desired:-1}" ]]; then
      return 0
    fi
    sleep 2
  done
  return 1
}

# If a previous run left a backup, put the pristine Corefile back before
# taking a fresh snapshot.
if [[ -s "$BACKUP" ]]; then
  info "Restoring the previous CoreDNS Corefile..."
  coredns_set_corefile "$BACKUP" || warn "Could not restore the previous Corefile."
  wait_coredns_ready 120 || warn "CoreDNS did not become Ready after restoring the Corefile."
fi

info "Resetting namespace $NS..."
delete_namespaces "$NS"

info "Backing up the current CoreDNS Corefile to $BACKUP..."
coredns_get_corefile > "$BACKUP"
if [[ ! -s "$BACKUP" ]]; then
  rm -f "$BACKUP"
  die "Could not read the CoreDNS Corefile (ConfigMap kube-system/coredns)."
fi

kubectl create namespace "$NS" >/dev/null

info "Creating the backend Deployment/Service and the client Pod..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: backend
  namespace: cka-n03
  labels:
    app: backend
spec:
  replicas: 1
  selector:
    matchLabels:
      app: backend
  template:
    metadata:
      labels:
        app: backend
    spec:
      containers:
        - name: backend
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
  name: backend
  namespace: cka-n03
spec:
  type: ClusterIP
  selector:
    app: backend
  ports:
    - name: http
      port: 80
      targetPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: cka-n03
  labels:
    app: client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the backend Deployment and Pod client (image pull may take a while)..."
wait_deployment "$NS" backend 240 \
  || die "Deployment backend did not become ready. Check image pulls with: kubectl -n $NS get pods"

kubectl -n "$NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

wait_coredns_ready 120 || die "CoreDNS did not become Ready."

if timeout 10 kubectl -n "$NS" exec client -- nslookup api.internal. >/dev/null 2>&1; then
  warn "api.internal. already resolves; a previous DNS change may still be active."
else
  info "Confirmed: api.internal. does not resolve yet."
fi

info "Scenario ready. Work in namespace $NS."
info "Target: api.internal. must resolve to Service backend's ClusterIP."
