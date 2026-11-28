#!/usr/bin/env bash
# Prepares the scenario for the "Proxy path" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n09

kubectl -n kube-system get configmap kube-proxy >/dev/null 2>&1 \
  || die "ConfigMap kube-system/kube-proxy not found; this exercise needs a kube-proxy DaemonSet."
kubectl -n kube-system get daemonset kube-proxy >/dev/null 2>&1 \
  || die "DaemonSet kube-system/kube-proxy not found; this exercise needs a kube-proxy DaemonSet."

# Ensure the exercise starts from the iptables proxier even after a previous run.
mode=$(kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.mode}' 2>/dev/null || true)
if [[ "$mode" != "iptables" ]]; then
  info "Restoring kube-proxy mode to iptables..."
  kubectl -n kube-system patch configmap kube-proxy --type merge \
    -p '{"data":{"mode":"iptables"}}' >/dev/null
  kubectl -n kube-system rollout restart daemonset/kube-proxy >/dev/null
  kubectl -n kube-system rollout status daemonset/kube-proxy --timeout=180s >/dev/null \
    || warn "kube-proxy did not fully roll out after switching back to iptables."
fi
rm -f "$SCRIPT_DIR/mode.txt"

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Creating Deployment web, Service web and Pod client..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: cka-n09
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
  name: web
  namespace: cka-n09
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
  namespace: cka-n09
  labels:
    app: client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for Deployment web and Pod client (image pull may take a while)..."
wait_deployment "$NS" web 240 \
  || die "Deployment web did not become ready. Check image pulls with: kubectl -n $NS get pods"
kubectl -n "$NS" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

info "Checking that Service web is reachable before the exercise..."
reachable=0
for _ in $(seq 1 15); do
  if timeout 20 kubectl -n "$NS" exec client -- \
      wget -q -O /dev/null -T 3 "http://web.$NS.svc.cluster.local/" >/dev/null 2>&1; then
    reachable=1
    break
  fi
  sleep 2
done
if [[ "$reachable" -eq 1 ]]; then
  info "Confirmed: Pod client reaches Service web through the iptables proxier."
else
  warn "Pod client cannot reach Service web yet; kube-proxy may still be converging."
  warn "Check: kubectl -n kube-system get pods -l k8s-app=kube-proxy"
fi

info "Scenario ready. Work in namespace $NS and on every node."
