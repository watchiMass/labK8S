# Solution — NetworkPolicy

## Root cause / approach

A NetworkPolicy selects Pods by label and restricts their ingress/egress traffic. Without a policy everything is allowed; once a policy targets a Pod, only explicitly allowed traffic passes. The CNI must enforce it (Calico, Cilium; not the Minikube default CNI).

## Steps

```bash
bash setup.sh   # creates the namespace and the frontend/backend/attacker pods

cat <<'EOF' | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-policy
  namespace: exercise-05
spec:
  podSelector:
    matchLabels:
      role: backend
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          role: frontend
    ports:
    - protocol: TCP
      port: 80
  egress:
  - ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
EOF
```

## Verification

```bash
BACKEND_IP=$(kubectl get pod backend -n exercise-05 -o jsonpath='{.status.podIP}')
kubectl exec frontend -n exercise-05 -- wget -qO- -T 3 "http://$BACKEND_IP"
kubectl exec attacker -n exercise-05 -- wget -qO- -T 3 "http://$BACKEND_IP" || echo "attacker blocked"
bash validate.sh
```

## Notes

The DNS egress rule has no `to:`: port 53 is allowed to any destination. `attacker` does not have the `role=frontend` label, so it is blocked. `setup.sh` refuses to reuse an existing `exercise-05` namespace; run `reset.sh` before starting over.
