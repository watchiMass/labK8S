# Solution — NetworkPolicies between frontend, backend and database

## Root cause / approach

Without a NetworkPolicy, all traffic is allowed. As soon as a policy selects a Pod with `policyTypes`, all traffic not explicitly allowed is denied. The `setup.sh` Pods carry `tier=frontend|backend|database`, and each namespace is automatically labeled `kubernetes.io/metadata.name`. The CNI (Calico/Cilium) must enforce the policies.

## Steps

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: frontend-isolation, namespace: frontend}
spec:
  podSelector: {}
  policyTypes: [Ingress, Egress]
  egress:
  - to: [{namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: kube-system}}}]
    ports: [{protocol: UDP, port: 53}, {protocol: TCP, port: 53}]
  - to:
    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: backend}}
      podSelector: {matchLabels: {tier: backend}}
    ports: [{protocol: TCP, port: 8080}]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: backend-isolation, namespace: backend}
spec:
  podSelector: {}
  policyTypes: [Ingress, Egress]
  ingress:
  - from:
    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: frontend}}
      podSelector: {matchLabels: {tier: frontend}}
    ports: [{protocol: TCP, port: 8080}]
  egress:
  - to: [{namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: kube-system}}}]
    ports: [{protocol: UDP, port: 53}, {protocol: TCP, port: 53}]
  - to:
    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: database}}
      podSelector: {matchLabels: {tier: database}}
    ports: [{protocol: TCP, port: 6379}]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: database-isolation, namespace: database}
spec:
  podSelector: {}
  policyTypes: [Ingress, Egress]
  ingress:
  - from:
    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: backend}}
      podSelector: {matchLabels: {tier: backend}}
    ports: [{protocol: TCP, port: 6379}]
  egress:
  - to: [{namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: kube-system}}}]
    ports: [{protocol: UDP, port: 53}, {protocol: TCP, port: 53}]
EOF
```
## Verification

```bash
bash validate.sh
```

## Notes

- Checked flows: frontend→backend:8080 allowed, backend→database:6379 allowed, frontend→database blocked, backend→frontend blocked, DNS resolved in all three namespaces.
- `policyTypes: [Ingress, Egress]` without a matching rule means "deny all" for that direction: this is the required default deny.
- If a denied flow succeeds, first verify that the CNI enforces NetworkPolicies; `reset.sh` refuses to delete the namespaces without the marker created by `setup.sh`.
