#!/usr/bin/env bash
# Prepares the scenario for the "Egress policy" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

CLIENT_NS=cka-n06
TARGET_NS=cka-n06-target

info "Resetting namespaces $CLIENT_NS and $TARGET_NS..."
delete_namespaces "$CLIENT_NS" "$TARGET_NS"

kubectl create namespace "$CLIENT_NS" >/dev/null
kubectl create namespace "$TARGET_NS" >/dev/null

info "Creating the api Service, the client Pod and the default-deny egress policy..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: cka-n06-target
  labels:
    app: api
spec:
  replicas: 1
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
    spec:
      containers:
        - name: api
          image: hashicorp/http-echo:1.0
          args:
            - "-listen=:5678"
            - "-text=api"
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: api
  namespace: cka-n06-target
spec:
  type: ClusterIP
  selector:
    app: api
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: cka-n06
  labels:
    app: client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-egress
  namespace: cka-n06
spec:
  podSelector: {}
  policyTypes:
    - Egress
  egress: []
YAML

info "Waiting for the api Deployment and Pod client (image pull may take a while)..."
wait_deployment "$TARGET_NS" api 240 \
  || die "Deployment api did not become ready. Check image pulls with: kubectl -n $TARGET_NS get pods"
kubectl -n "$CLIENT_NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

info "Checking that the outbound traffic is currently denied..."
denied=0
for _ in $(seq 1 15); do
  if ! timeout 20 kubectl -n "$CLIENT_NS" exec client -- \
      wget -q -O /dev/null -T 3 "http://api.$TARGET_NS.svc.cluster.local/" >/dev/null 2>&1; then
    denied=1
    break
  fi
  sleep 2
done
if [[ "$denied" -eq 1 ]]; then
  info "Confirmed: Pod client cannot reach api yet."
else
  warn "Pod client can still reach api; the CNI may not enforce NetworkPolicy."
fi

info "Scenario ready. Work in namespace $CLIENT_NS; the target is $TARGET_NS."
info "External IPs: 1.1.1.1 (allowed, TCP/80) and 1.0.0.1 (must stay denied)."
