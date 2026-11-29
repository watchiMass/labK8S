#!/usr/bin/env bash
# Validates the "Install a CNI with NetworkPolicy Enforcement" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NAMESPACE="cka-cni-smoke-$$"
policy_file=""

cleanup() {
  kubectl delete namespace "$NAMESPACE" --ignore-not-found=true >/dev/null 2>&1 || true
  [[ -n "$policy_file" ]] && rm -f "$policy_file"
}
trap cleanup EXIT

# Temporary smoke-test namespace and Pods.
kubectl create namespace "$NAMESPACE" >/dev/null 2>&1 || true
kubectl run backend -n "$NAMESPACE" --image=nginx:1.28 --labels=role=backend >/dev/null 2>&1 || true
kubectl run frontend -n "$NAMESPACE" --image=busybox:1.36 --labels=role=frontend \
  --command -- sleep 3600 >/dev/null 2>&1 || true
kubectl run attacker -n "$NAMESPACE" --image=busybox:1.36 --labels=role=attacker \
  --command -- sleep 3600 >/dev/null 2>&1 || true

check "Temporary backend, frontend and attacker Pods are Ready" \
  kubectl -n "$NAMESPACE" wait --for=condition=Ready pod --all --timeout=120s

policy_file=$(mktemp)
cat > "$policy_file" <<EOF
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

check "Temporary NetworkPolicy backend-ingress is accepted by the API" \
  kubectl apply -f "$policy_file"

backend_ip=$(kubectl -n "$NAMESPACE" get pod backend -o jsonpath='{.status.podIP}' 2>/dev/null || true)

check "Frontend Pod reaches the backend on TCP/80" \
  bash -c 'kubectl -n "$1" exec frontend -- wget -qO- -T 5 "http://$2" >/dev/null 2>&1' \
  _ "$NAMESPACE" "$backend_ip"

attacker_blocked() {
  local ns="$1" ip
  kubectl -n "$ns" get networkpolicy backend-ingress >/dev/null 2>&1 || return 1
  pod_ready "$ns" attacker || return 1
  pod_ready "$ns" backend || return 1
  ip=$(kubectl -n "$ns" get pod backend -o jsonpath='{.status.podIP}' 2>/dev/null) || return 1
  [[ -n "$ip" ]] || return 1
  ! kubectl -n "$ns" exec attacker -- wget -qO- -T 3 "http://$ip" >/dev/null 2>&1
}

check "Attacker Pod is blocked by the NetworkPolicy" attacker_blocked "$NAMESPACE"

summary
