#!/usr/bin/env bash
set -euo pipefail

kubectl rollout status deployment/tigera-operator -n tigera-operator --timeout=180s
kubectl wait --for=condition=Ready pod -n calico-system -l k8s-app=calico-node --timeout=180s

mapfile -t NODES < <(kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')
if (( ${#NODES[@]} < 2 )); then
  echo "Two nodes are required to validate inter-node communication." >&2
  exit 1
fi

NAMESPACE="cka-calico-smoke-$$"
kubectl create namespace "$NAMESPACE"
trap 'kubectl delete namespace "$NAMESPACE" --ignore-not-found=true >/dev/null 2>&1 || true' EXIT

cat <<EOF | kubectl apply -f -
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
kubectl wait -n "$NAMESPACE" --for=condition=Ready pod --all --timeout=180s

BACKEND_IP="$(kubectl get pod backend -n "$NAMESPACE" -o jsonpath='{.status.podIP}')"
kubectl exec frontend -n "$NAMESPACE" -- wget -qO- -T 5 "http://$BACKEND_IP" >/dev/null

cat <<EOF | kubectl apply -f -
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

if kubectl exec attacker -n "$NAMESPACE" -- wget -qO- -T 3 "http://$BACKEND_IP" >/dev/null; then
  echo "NetworkPolicy not enforced: the attacker reached the backend." >&2
  exit 1
fi
kubectl get nodes
echo "Calico communicates between nodes and enforces the NetworkPolicies."
