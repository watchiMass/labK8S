#!/usr/bin/env bash
# Prepares the scenario for the "Ingress policy" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

APP=cka-n05
MON=cka-n05-mon

info "Resetting namespaces $APP and $MON..."
delete_namespaces "$APP" "$MON"

kubectl create namespace "$APP" >/dev/null
kubectl create namespace "$MON" >/dev/null
kubectl label namespace "$MON" access=monitoring >/dev/null

info "Creating the api Deployment and Service, the test Pods, and the default-deny policy..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: cka-n05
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
  namespace: cka-n05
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
  name: frontend
  namespace: cka-n05
  labels:
    role: frontend
spec:
  containers:
    - name: frontend
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: other
  namespace: cka-n05
  labels:
    role: other
spec:
  containers:
    - name: other
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: monitor
  namespace: cka-n05-mon
  labels:
    access: monitoring
spec:
  containers:
    - name: monitor
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: intruder
  namespace: cka-n05-mon
  labels:
    access: none
spec:
  containers:
    - name: intruder
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: cka-n05
spec:
  podSelector: {}
  policyTypes:
    - Ingress
  ingress: []
YAML

info "Waiting for the api Deployment and the test Pods (image pull may take a while)..."
wait_deployment "$APP" api 240 \
  || die "Deployment api did not become ready. Check image pulls with: kubectl -n $APP get pods"

kubectl -n "$APP" wait --for=condition=Ready pod/frontend --timeout=180s >/dev/null \
  || die "Pod frontend did not become ready."
kubectl -n "$APP" wait --for=condition=Ready pod/other --timeout=180s >/dev/null \
  || die "Pod other did not become ready."
kubectl -n "$MON" wait --for=condition=Ready pod/monitor --timeout=180s >/dev/null \
  || die "Pod monitor did not become ready."
kubectl -n "$MON" wait --for=condition=Ready pod/intruder --timeout=180s >/dev/null \
  || die "Pod intruder did not become ready."

info "Checking that the inbound traffic is currently denied..."
denied=0
for _ in $(seq 1 15); do
  if ! timeout 20 kubectl -n "$APP" exec frontend -- \
      wget -q -O /dev/null -T 3 "http://api.$APP.svc.cluster.local/" >/dev/null 2>&1; then
    denied=1
    break
  fi
  sleep 2
done
if [[ "$denied" -eq 1 ]]; then
  info "Confirmed: Pod frontend cannot reach api yet."
else
  warn "Pod frontend can still reach api; the CNI may not enforce NetworkPolicy."
fi

info "Scenario ready. Work in namespaces $APP and $MON."
