# Solution — Policy matrix

> Read this after attempting the exercise.

## Symptom

The four namespaces each contain a `default-deny` NetworkPolicy
(`podSelector: {}`, `policyTypes: [Ingress, Egress]`). All flows are therefore
denied in both directions: `front` reaches neither `api` nor `db`, `api-client`
does not reach `db`, `ops` reaches nothing, and even DNS resolution fails since
the requests to CoreDNS are egress traffic that is also blocked.

The validator checks behavior, not the NetworkPolicy objects created: you
must therefore open **exactly** the requested matrix and then verify each
direction.

## Diagnosis

```bash
kubectl get networkpolicy -A
kubectl -n cka-n10-front get networkpolicy default-deny -o yaml
```

The `default-deny` selects all Pods (`podSelector: {}`) and declares both
`Ingress` and `Egress` with empty rule lists: everything is denied.

Test a flow allowed by the matrix but still blocked:

```bash
kubectl -n cka-n10-front exec front -- \
  wget -q -O - -T 4 http://api.cka-n10-api.svc.cluster.local/
```

The command times out (or fails to resolve the name). Verify that the Services
and their endpoints do exist, to rule out a selector problem:

```bash
kubectl -n cka-n10-api get service api
kubectl -n cka-n10-api get endpointslices -l kubernetes.io/service-name=api
kubectl -n cka-n10-db  get service db
kubectl -n cka-n10-db  get endpointslices -l kubernetes.io/service-name=db
```

The endpoints are present: the block indeed comes from the NetworkPolicies.

Test DNS directly:

```bash
kubectl -n cka-n10-front exec front -- \
  nslookup kubernetes.default.svc.cluster.local
```

The failure is normal: `default-deny` blocks port 53 on egress.

## Fix

### Principle

With a default policy that denies **ingress and egress**, a flow
is allowed only if **two** conditions are met:

1. an **egress** policy in the source namespace allows the destination
   (or port 53 for DNS);
2. an **ingress** policy in the destination namespace allows the
   source.

Therefore, for each flow in the matrix, you need a rule on the source side and a
rule on the destination side. NetworkPolicy ports always designate the
**container port** (`5678` for `api`, `5432` for `db`), never the Service
port.

The `kubernetes.io/metadata.name` label is set automatically on every
namespace since Kubernetes 1.21; it lets you write `namespaceSelector`
without labeling the namespaces by hand.

### Ingress on the destination side

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow-ingress
  namespace: cka-n10-api
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
    - Ingress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-front
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-ops
      ports:
        - protocol: TCP
          port: 5678
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-allow-ingress
  namespace: cka-n10-db
spec:
  podSelector:
    matchLabels:
      app: db
  policyTypes:
    - Ingress
  ingress:
    - from:
        # AND: app=api-client Pods in the cka-n10-api namespace
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-api
          podSelector:
            matchLabels:
              app: api-client
        # OR: any Pod in the cka-n10-ops namespace
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-ops
      ports:
        - protocol: TCP
          port: 5432
```

Within a single `from` entry, `namespaceSelector` and `podSelector` are
**combined with AND**. Two distinct entries of the `from` list are
**combined with OR**. This is what allows `api-client` (the only client in the
`cka-n10-api` namespace) while denying the `api` Pod itself.

### Egress on the source side (DNS included)

DNS is an egress flow to CoreDNS in `kube-system` (`k8s-app=kube-dns`,
port 53 UDP and TCP). Without this rule, no client can resolve a name,
even if the application flow is allowed.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: front-egress
  namespace: cka-n10-front
spec:
  podSelector:
    matchLabels:
      app: front
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-api
          podSelector:
            matchLabels:
              app: api
      ports:
        - protocol: TCP
          port: 5678
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-client-egress
  namespace: cka-n10-api
spec:
  podSelector:
    matchLabels:
      app: api-client
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-db
          podSelector:
            matchLabels:
              app: db
      ports:
        - protocol: TCP
          port: 5432
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-client-egress
  namespace: cka-n10-db
spec:
  podSelector:
    matchLabels:
      app: db-client
  policyTypes:
    - Egress
  egress:
    # DNS only: db-client -> api must remain denied.
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: ops-egress
  namespace: cka-n10-ops
spec:
  podSelector:
    matchLabels:
      app: ops
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-api
          podSelector:
            matchLabels:
              app: api
      ports:
        - protocol: TCP
          port: 5678
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-db
          podSelector:
            matchLabels:
              app: db
      ports:
        - protocol: TCP
          port: 5432
```

Apply the whole set:

```bash
kubectl apply -f matrix.yaml
```

The four `default-deny` policies remain in place: the new policies only
add authorizations, they neither replace nor delete the default
policy. The `front` Pod has no egress rule to `cka-n10-db`, and the
`db-client` Pod has no egress rule to `cka-n10-api`: these flows remain denied.

### Matrix summary

| Source | Destination | Container port | Source egress | Destination ingress |
| --- | --- | --- | --- | --- |
| `front` | `api` | 5678 | `front-egress` | `api-allow-ingress` |
| `api-client` | `db` | 5432 | `api-client-egress` | `db-allow-ingress` |
| `ops` | `api` | 5678 | `ops-egress` | `api-allow-ingress` |
| `ops` | `db` | 5432 | `ops-egress` | `db-allow-ingress` |
| all clients | CoreDNS | 53 UDP/TCP | DNS rule of each egress | — |

## Verification

```bash
# Allowed flows (the response body must be "api" or "db")
kubectl -n cka-n10-front exec front -- \
  wget -q -O - -T 5 http://api.cka-n10-api.svc.cluster.local/
kubectl -n cka-n10-api exec api-client -- \
  wget -q -O - -T 5 http://db.cka-n10-db.svc.cluster.local/
kubectl -n cka-n10-ops exec ops -- \
  wget -q -O - -T 5 http://api.cka-n10-api.svc.cluster.local/
kubectl -n cka-n10-ops exec ops -- \
  wget -q -O - -T 5 http://db.cka-n10-db.svc.cluster.local/

# Denied flows (must time out)
kubectl -n cka-n10-front exec front -- \
  wget -q -O - -T 4 http://db.cka-n10-db.svc.cluster.local/
kubectl -n cka-n10-db exec db-client -- \
  wget -q -O - -T 4 http://api.cka-n10-api.svc.cluster.local/

# DNS from each client
for ns_pod in cka-n10-front:front cka-n10-api:api-client \
              cka-n10-db:db-client cka-n10-ops:ops; do
  ns=${ns_pod%%:*}
  pod=${ns_pod##*:}
  kubectl -n "$ns" exec "$pod" -- nslookup kubernetes.default.svc.cluster.local
done

# The default-deny policies are still there
kubectl get networkpolicy -A
```

`bash validate.sh` must print only `[PASS]` lines.

## Why this is realistic

- The "deny by default, then explicitly allow" model is the basis of
  zero-trust segmentation: a policy forgotten on one side (ingress or egress)
  is enough to break a flow, which explains the majority of
  NetworkPolicy incidents in production.
- Many teams forget that **DNS is egress traffic**: the outage shows up as
  application timeouts while the "business" rules seem
  correct.
- NetworkPolicy ports target the container port, not the Service
  port. Confusing `80` (the `api` Service) and `5678` (the `http-echo`
  container) is a classic mistake.
- The AND/OR semantics of `from` (`namespaceSelector` + `podSelector` in a
  single entry = AND, separate entries = OR) is explicitly tested in the CKA.
