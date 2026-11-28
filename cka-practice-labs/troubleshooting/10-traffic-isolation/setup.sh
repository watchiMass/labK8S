#!/usr/bin/env bash
# Prepares the scenario for the "Traffic isolation" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

APP=cka-t10-app
ADMIN=cka-t10-admin
BLOCKED=cka-t10-blocked

info "Resetting namespaces $APP, $ADMIN and $BLOCKED..."
delete_namespaces "$APP" "$ADMIN" "$BLOCKED"

kubectl create namespace "$APP" >/dev/null
kubectl create namespace "$ADMIN" >/dev/null
kubectl create namespace "$BLOCKED" >/dev/null
# Only the blocked namespace carries an access label; the admin namespace
# intentionally has none.
kubectl label namespace "$BLOCKED" access=blocked >/dev/null

info "Creating workloads, the Service and the NetworkPolicies..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: cka-t10-app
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
  namespace: cka-t10-app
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
  namespace: cka-t10-app
  labels:
    app: client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: other
  namespace: cka-t10-app
  labels:
    app: other
spec:
  containers:
    - name: other
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: admin
  namespace: cka-t10-admin
  labels:
    app: admin
spec:
  containers:
    - name: admin
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: blocked
  namespace: cka-t10-blocked
  labels:
    app: blocked
spec:
  containers:
    - name: blocked
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: cka-t10-app
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-admin
  namespace: cka-t10-app
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
    - Ingress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              access: admin
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-client-ingress
  namespace: cka-t10-app
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app: client
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-client-egress
  namespace: cka-t10-app
spec:
  podSelector:
    matchLabels:
      app: client
  policyTypes:
    - Egress
  egress:
    - to:
        - podSelector:
            matchLabels:
              app: api
      ports:
        - protocol: TCP
          port: 5678
YAML

info "Waiting for the api Deployment (image pull may take a while)..."
wait_deployment "$APP" api 240 \
  || die "Deployment api did not become ready. Check image pulls with: kubectl -n $APP get pods"

kubectl -n "$APP" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."
kubectl -n "$APP" wait --for=condition=Ready pod/other --timeout=180s >/dev/null \
  || die "Pod other did not become ready."
kubectl -n "$ADMIN" wait --for=condition=Ready pod/admin --timeout=180s >/dev/null \
  || die "Pod admin did not become ready."
kubectl -n "$BLOCKED" wait --for=condition=Ready pod/blocked --timeout=180s >/dev/null \
  || die "Pod blocked did not become ready."

info "Checking that the connectivity fault is observable..."
dns_fault=0
for _ in $(seq 1 15); do
  if ! timeout 20 kubectl -n "$APP" exec client -- \
      nslookup "api.$APP.svc.cluster.local" >/dev/null 2>&1; then
    dns_fault=1
    break
  fi
  sleep 2
done
if [[ "$dns_fault" -eq 1 ]]; then
  info "Confirmed: client cannot resolve Service names."
else
  warn "client can still resolve Service names; the CNI may not enforce NetworkPolicy."
fi

admin_denied=0
for _ in $(seq 1 10); do
  if ! timeout 20 kubectl -n "$ADMIN" exec admin -- \
      wget -q -O - -T 3 "http://api.$APP.svc.cluster.local/" >/dev/null 2>&1; then
    admin_denied=1
    break
  fi
  sleep 2
done
if [[ "$admin_denied" -eq 1 ]]; then
  info "Confirmed: admin cannot open an HTTP connection to api."
else
  warn "admin can still reach api; the CNI may not enforce NetworkPolicy."
fi

info "Scenario ready. Work across namespaces $APP, $ADMIN and $BLOCKED."
