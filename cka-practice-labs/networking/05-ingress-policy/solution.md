# Solution — Ingress policy

> Read this after attempting the exercise.

## Symptom

No Pod can reach `http://api.cka-n05.svc.cluster.local/`, neither
from `frontend` nor from `monitor`. Even the Pods in the `cka-n05` namespace
that should be legitimate are blocked: the `default-deny` policy
isolates all Pods in the namespace for inbound traffic.

## Diagnosis

### 1. List the policies in place

```bash
kubectl -n cka-n05 get networkpolicy
kubectl -n cka-n05 describe networkpolicy default-deny
```

`default-deny` has `podSelector: {}` (all Pods in the namespace) and
`policyTypes: [Ingress]` with `ingress: []`. A policy whose
`ingress` list is empty denies **all** inbound traffic: NetworkPolicy policies
are additive, and the default deny applies as soon as a
policy selects a Pod. There is no other policy that
would allow anything.

### 2. Verify the labels actually carried

```bash
kubectl -n cka-n05 get pods --show-labels
kubectl -n cka-n05-mon get pods --show-labels
kubectl get namespace cka-n05-mon --show-labels
```

- The `api` Pod (created by the Deployment) carries `app=api`.
- `frontend` carries `role=frontend`, `other` carries `role=other`.
- `monitor` carries `access=monitoring`, `intruder` carries `access=none`.
- The `cka-n05-mon` namespace carries the label `access=monitoring` (but
  `intruder` does not carry the corresponding Pod label).

### 3. Verify the actual container port

```bash
kubectl -n cka-n05 get deployment api \
  -o jsonpath='{.spec.template.spec.containers[0].ports[0]}'; echo
kubectl -n cka-n05 get service api -o jsonpath='{.spec.ports[0]}'; echo
```

The Service exposes port 80 and targets `5678`. A NetworkPolicy filters on the
**container port** (5678), not the Service port (80): it is `5678` that must be
allowed.

## Fix

Create a single `api-allow` policy that selects the `api` Pods and
allows two distinct sources for inbound traffic:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow
  namespace: cka-n05
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              role: frontend
        - namespaceSelector:
            matchLabels:
              access: monitoring
          podSelector:
            matchLabels:
              access: monitoring
      ports:
        - protocol: TCP
          port: 5678
```

```bash
kubectl apply -f api-allow.yaml
```

Key points of the semantics:

- Within **a single element** of the `from` list, `podSelector` and
  `namespaceSelector` are combined with **AND**. The element
  `namespaceSelector: access=monitoring` + `podSelector: access=monitoring`
  therefore only allows `access=monitoring` Pods located in a namespace
  `access=monitoring`. `intruder` (`access=none`) is excluded.
- The **distinct** elements of `from` are combined with **OR**. The
  `podSelector: role=frontend` alone applies to the policy's namespace,
  so only to the `cka-n05` Pods: `frontend` is allowed, `other` is not.
- The ports refer to the container port (`5678`), not the Service port.
- `default-deny` is not deleted: policies add up, and traffic is allowed if
  **at least one** policy allows it.

## Verification

```bash
# Allowed: must return "api"
kubectl -n cka-n05 exec frontend -- \
  wget -q -O - -T 5 http://api.cka-n05.svc.cluster.local/

# Allowed: must return "api"
kubectl -n cka-n05-mon exec monitor -- \
  wget -q -O - -T 5 http://api.cka-n05.svc.cluster.local/

# Denied: must time out
kubectl -n cka-n05 exec other -- \
  wget -q -O /dev/null -T 5 http://api.cka-n05.svc.cluster.local/

# Denied: must time out
kubectl -n cka-n05-mon exec intruder -- \
  wget -q -O /dev/null -T 5 http://api.cka-n05.svc.cluster.local/
```

Final policy check:

```bash
kubectl -n cka-n05 get networkpolicy
```

Both `api-allow` and `default-deny` must be present.

## Why this is realistic

- In a multi-tenant setup, you keep a default-deny policy and explicitly open
  only the strict minimum needed. The AND/OR distinction between
  `namespaceSelector` and `podSelector` is one of the classic exam
  pitfalls: a `namespaceSelector` alone would open the entire namespace, whereas
  here only the `monitor` Pod should get through.
- Filtering on the container port (not the Service port) is also a
  common mistake: the policy is evaluated at the Pod level, after the
  Service translation.
- Verifying by behavior (request allowed/denied) is preferable to simply
  inspecting the YAML: it proves that the CNI actually enforces the policy.
