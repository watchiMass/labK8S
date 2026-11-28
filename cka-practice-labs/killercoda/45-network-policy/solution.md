# Solution — A single minimal backend NetworkPolicy

## Root cause / approach

The three files in `~/network-policies` are not equivalent:

- `policy-x`: `podSelector: {}` and `ingress: [{}]` allow all Pods from all
  sources on all ports. Too permissive.
- `policy-y`: allows the `frontend` namespace **and** an `ipBlock`
  `172.16.0.0/16`. The `ipBlock` opens a large CIDR and is rejected.
- `policy-z`: the right approach (`namespaceSelector name=frontend`, TCP/80),
  but its second peer `podSelector app=frontend` is unnecessary.

The strictly minimal version selects `app=backend` and allows only the
`frontend` namespace on TCP/80, without `ipBlock`. The files are not applied;
a single policy is deployed.

## Steps

```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-allow-frontend
  namespace: backend
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: frontend
    ports:
    - protocol: TCP
      port: 80
EOF
```

## Verification

```bash
bash validate.sh
```

## Notes

- The `frontend` namespace is labeled `name=frontend` by `setup.sh`; that is
  the label targeted by the `namespaceSelector`.
- The validator requires exactly one policy in `backend`, a `podSelector`
  `app=backend`, a `policyTypes` containing `Ingress`, TCP/80 ports, and
  **no** `ipBlock`.
- Do not apply the three files: they would create three policies and fail the
  "single policy" check.
