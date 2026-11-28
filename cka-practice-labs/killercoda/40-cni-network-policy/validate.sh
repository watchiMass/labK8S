#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="cka-cni-smoke-$$"
kubectl create namespace "$NAMESPACE"
trap 'kubectl delete namespace "$NAMESPACE" --ignore-not-found=true >/dev/null 2>&1 || true' EXIT

kubectl run backend -n "$NAMESPACE" --image=nginx:1.28 --labels=role=backend
kubectl run frontend -n "$NAMESPACE" --image=busybox:1.36 --labels=role=frontend \
  --command -- sleep 3600
kubectl run attacker -n "$NAMESPACE" --image=busybox:1.36 --labels=role=attacker \
  --command -- sleep 3600
kubectl wait -n "$NAMESPACE" --for=condition=Ready pod --all --timeout=120s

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

BACKEND_IP="$(kubectl get pod backend -n "$NAMESPACE" -o jsonpath='{.status.podIP}')"
kubectl exec frontend -n "$NAMESPACE" -- wget -qO- -T 5 "http://$BACKEND_IP" >/dev/null
if kubectl exec attacker -n "$NAMESPACE" -- wget -qO- -T 3 "http://$BACKEND_IP" >/dev/null; then
  echo "NetworkPolicy not enforced: the attacker reached the backend." >&2
  exit 1
fi

echo "Pods communicate and NetworkPolicy is effectively enforced."
