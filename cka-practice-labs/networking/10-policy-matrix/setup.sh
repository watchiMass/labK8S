#!/usr/bin/env bash
# Prepares the scenario for the "Policy matrix" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

FRONT=cka-n10-front
API=cka-n10-api
DB=cka-n10-db
OPS=cka-n10-ops

info "Resetting namespaces $FRONT, $API, $DB and $OPS..."
delete_namespaces "$FRONT" "$API" "$DB" "$OPS"

for ns in "$FRONT" "$API" "$DB" "$OPS"; do
  kubectl create namespace "$ns" >/dev/null
done

info "Creating the workloads, the Services and the default-deny policies..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: cka-n10-api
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
  namespace: cka-n10-api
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
  name: api-client
  namespace: cka-n10-api
  labels:
    app: api-client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: db
  namespace: cka-n10-db
  labels:
    app: db
spec:
  replicas: 1
  selector:
    matchLabels:
      app: db
  template:
    metadata:
      labels:
        app: db
    spec:
      containers:
        - name: db
          image: hashicorp/http-echo:1.0
          args:
            - "-listen=:5432"
            - "-text=db"
          ports:
            - name: db
              containerPort: 5432
---
apiVersion: v1
kind: Service
metadata:
  name: db
  namespace: cka-n10-db
spec:
  type: ClusterIP
  selector:
    app: db
  ports:
    - name: db
      port: 5432
      targetPort: 5432
---
apiVersion: v1
kind: Pod
metadata:
  name: db-client
  namespace: cka-n10-db
  labels:
    app: db-client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: front
  namespace: cka-n10-front
  labels:
    app: front
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: ops
  namespace: cka-n10-ops
  labels:
    app: ops
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: cka-n10-front
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: cka-n10-api
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: cka-n10-db
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: cka-n10-ops
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress
YAML

info "Waiting for the api and db Deployments (image pull may take a while)..."
wait_deployment "$API" api 240 \
  || die "Deployment api did not become ready. Check image pulls with: kubectl -n $API get pods"
wait_deployment "$DB" db 240 \
  || die "Deployment db did not become ready. Check image pulls with: kubectl -n $DB get pods"

info "Waiting for the client Pods..."
kubectl -n "$FRONT" wait --for=condition=Ready pod/front --timeout=180s >/dev/null \
  || die "Pod front did not become ready."
kubectl -n "$API" wait --for=condition=Ready pod/api-client --timeout=180s >/dev/null \
  || die "Pod api-client did not become ready."
kubectl -n "$DB" wait --for=condition=Ready pod/db-client --timeout=180s >/dev/null \
  || die "Pod db-client did not become ready."
kubectl -n "$OPS" wait --for=condition=Ready pod/ops --timeout=180s >/dev/null \
  || die "Pod ops did not become ready."

info "Checking that the default-deny policies block traffic..."
denied=0
for _ in $(seq 1 10); do
  if ! timeout 20 kubectl -n "$FRONT" exec front -- \
      wget -q -O - -T 4 "http://api.$API.svc.cluster.local/" >/dev/null 2>&1; then
    denied=1
    break
  fi
  sleep 2
done
if [[ "$denied" -eq 1 ]]; then
  info "Confirmed: front cannot reach api while only default-deny applies."
else
  warn "front can still reach api; the CNI may not enforce NetworkPolicy."
fi

info "Scenario ready. Work in namespaces $FRONT, $API, $DB and $OPS."
