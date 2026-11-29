#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

check "Tigera operator Deployment rolls out" \
  kubectl rollout status deployment/tigera-operator -n tigera-operator --timeout=180s

check "Calico node Pods become Ready" \
  kubectl wait --for=condition=Ready pod -n calico-system -l k8s-app=calico-node --timeout=180s

mapfile -t NODES < <(kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null)
check "At least two nodes are available for the smoke test" test "${#NODES[@]}" -ge 2

if (( ${#NODES[@]} < 2 )); then
  info "Skipping the inter-node smoke test: two nodes are required."
  summary
fi

NAMESPACE="cka-calico-smoke-$$"
kubectl create namespace "$NAMESPACE" >/dev/null 2>&1 || true
trap 'kubectl delete namespace "$NAMESPACE" --ignore-not-found=true >/dev/null 2>&1 || true' EXIT

cat <<EOF | kubectl apply -f - >/dev/null 2>&1 || true
apiVersion: v1
kind: Pod
metadata:
  name: backend
  namespace: $NAMESPACE
  labels:
    role: backend
spec:
  nodeName: ${NODES[1]}
  containers:
  - name: nginx
    image: nginx:1.28
    ports:
    - containerPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: frontend
  namespace: $NAMESPACE
  labels:
    role: frontend
spec:
  nodeName: ${NODES[0]}
  containers:
  - name: client
    image: busybox:1.36
    command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: attacker
  namespace: $NAMESPACE
  labels:
    role: attacker
spec:
  nodeName: ${NODES[0]}
  containers:
  - name: client
    image: busybox:1.36
    command: ["sh", "-c", "sleep 3600"]
EOF

kubectl wait -n "$NAMESPACE" --for=condition=Ready pod --all --timeout=180s >/dev/null 2>&1 || true

ready_pods=$(kubectl -n "$NAMESPACE" get pods \
  -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' \
  2>/dev/null | grep -c '^True$' || true)
check_eq "Smoke-test Pods are Ready" "$ready_pods" "3"

BACKEND_IP="$(kubectl get pod backend -n "$NAMESPACE" -o jsonpath='{.status.podIP}' 2>/dev/null || true)"

check "frontend reaches backend over HTTP" \
  bash -c 'kubectl exec frontend -n "$1" -- wget -qO- -T 5 "http://$2" >/dev/null' _ "$NAMESPACE" "$BACKEND_IP"

cat <<EOF | kubectl apply -f - >/dev/null 2>&1 || true
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-ingress
  namespace: $NAMESPACE
spec:
  podSelector:
    matchLabels:
      role: backend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          role: frontend
    ports:
    - protocol: TCP
      port: 80
EOF

attacker_is_blocked() {
  kubectl get networkpolicy backend-ingress -n "$NAMESPACE" >/dev/null 2>&1 || return 1
  pod_ready "$NAMESPACE" attacker || return 1
  pod_ready "$NAMESPACE" backend || return 1
  [[ -n "$BACKEND_IP" ]] || return 1
  ! kubectl exec attacker -n "$NAMESPACE" -- wget -qO- -T 3 "http://$BACKEND_IP" >/dev/null 2>&1
}

check "NetworkPolicy blocks the attacker from reaching the backend" attacker_is_blocked

summary
