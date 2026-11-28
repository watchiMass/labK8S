#!/usr/bin/env bash
# Prepares the scenario for the "Name resolution" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t08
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

if [[ -s "$BACKUP" ]]; then
  info "Restoring the previous CoreDNS Corefile..."
  coredns_set_corefile "$BACKUP" || warn "Could not restore the previous Corefile."
  wait_coredns_ready 120 || warn "CoreDNS did not become Ready after restoring the Corefile."
fi

info "Resetting namespace $NS..."
delete_namespaces "$NS"

info "Backing up the pristine CoreDNS Corefile to $BACKUP..."
coredns_get_corefile > "$BACKUP"
if [[ ! -s "$BACKUP" ]]; then
  rm -f "$BACKUP"
  die "Could not read the CoreDNS Corefile (ConfigMap kube-system/coredns)."
fi

info "Removing the cluster-zone configuration from the Corefile..."
tmp_corefile=$(mktemp)
sed '/^[[:space:]]*kubernetes /,/^[[:space:]]*}/d' "$BACKUP" > "$tmp_corefile"

if grep -Eq '^[[:space:]]*kubernetes[[:space:]]' "$tmp_corefile"; then
  rm -f "$tmp_corefile"
  die "Failed to remove the kubernetes plugin block from the Corefile."
fi
if ! grep -q '\.:53' "$tmp_corefile"; then
  rm -f "$tmp_corefile"
  die "The modified Corefile does not contain a server block; refusing to apply it."
fi

coredns_set_corefile "$tmp_corefile"
rm -f "$tmp_corefile"

info "Waiting for CoreDNS to become Ready..."
wait_coredns_ready 120 || die "CoreDNS did not become Ready after applying the Corefile."

kubectl create namespace "$NS" >/dev/null

info "Creating Deployment web (2 replicas), Service web and Pod client..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: cka-t08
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
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: cka-t08
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: cka-t08
  labels:
    app: client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the web Deployment and Pod client to become ready..."
wait_deployment "$NS" web 240 || die "Deployment web did not become ready."
kubectl -n "$NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

info "Waiting for the fault to become observable..."
deadline=$((SECONDS + 60))
while (( SECONDS < deadline )); do
  if ! kubectl -n "$NS" exec client -- \
      nslookup "web.$NS.svc.cluster.local" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
if kubectl -n "$NS" exec client -- \
    nslookup "web.$NS.svc.cluster.local" >/dev/null 2>&1; then
  warn "Service names still resolve from pod client; CoreDNS may still be converging."
else
  info "Fault injected: Service names no longer resolve from pod client."
fi

info "Scenario ready. Work in namespace $NS."
