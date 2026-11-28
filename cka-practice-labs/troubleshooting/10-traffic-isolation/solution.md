# Solution — Traffic isolation

> Read this after attempting the exercise.

## Symptom

The expected connectivity matrix is broken in two ways:

- from `client`, `nslookup api.cka-t10-app.svc.cluster.local` fails
  (`can't resolve ...`), so no HTTP call succeeds;
- from `admin`, DNS resolution works but `wget` to the Service
  remains blocked then expires.

The `blocked` Pod cannot reach `api`, and must continue to be unable to reach it.

## Diagnosis

### 1. Inventory of the policies

```bash
kubectl -n cka-t10-app get networkpolicy
kubectl -n cka-t10-app get networkpolicy default-deny -o yaml
kubectl -n cka-t10-app get networkpolicy allow-admin -o yaml
kubectl -n cka-t10-app get networkpolicy allow-client-egress -o yaml
```

We observe:

- `default-deny` selects all Pods (`podSelector: {}`) and declares
  `policyTypes: [Ingress, Egress]` without any rule: everything is denied by
  default in both directions;
- `allow-admin` allows Ingress to `app=api` from namespaces carrying
  the `access=admin` label;
- `allow-client-ingress` allows Ingress to `app=api` from the Pod
  `app=client`;
- `allow-client-egress` allows Egress from the Pod `app=client` to `app=api`
  on TCP port 5678, and nothing else.

The policies are **additive**: a flow is allowed as soon as a policy that
selects the Pod has a matching rule. `default-deny` does not cancel
the authorizations of other policies.

### 2. Why `client` does not resolve

```bash
kubectl -n cka-t10-app exec client -- \
  nslookup api.cka-t10-app.svc.cluster.local
```

DNS resolution is **Egress** traffic to the CoreDNS Pods in
`kube-system` on port 53 (UDP and TCP). However, the only Egress rules that
select `client` are those of `allow-client-egress`, limited to
`app=api:5678`. DNS is therefore not allowed and resolution fails.

Checking on the policy side:

```bash
kubectl -n cka-t10-app get networkpolicy allow-client-egress -o yaml
```

### 3. Why `admin` does not reach `api`

```bash
kubectl get namespace cka-t10-admin --show-labels
kubectl -n cka-t10-admin exec admin -- \
  nslookup api.cka-t10-app.svc.cluster.local
kubectl -n cka-t10-admin exec admin -- \
  wget -q -O - -T 3 http://api.cka-t10-app.svc.cluster.local/
```

DNS works: there is no Egress policy in `cka-t10-admin`, so
the Egress of `admin` is not restricted. However, Ingress to
`app=api` is only allowed from namespaces labeled `access=admin`
(`allow-admin`). The `cka-t10-admin` namespace does not have this label: the TCP
connection is refused and `wget` expires.

### 4. Why `blocked` is properly isolated

`blocked` lives in `cka-t10-blocked`, which is not the target of any
Ingress rule of `api`. Even if it can resolve the name, the connection to `api` is
refused. No rule that would allow it must be added.

## Fix

### 1. Label the admin namespace

The `namespaceSelector` of `allow-admin` compares labels carried by the
Namespace object itself, not the namespace name:

```bash
kubectl label namespace cka-t10-admin access=admin
```

### 2. Allow DNS for `client`

Add a dedicated Egress policy for the `client` Pod to CoreDNS:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-client-dns
  namespace: cka-t10-app
spec:
  podSelector:
    matchLabels:
      app: client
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
```

```bash
kubectl apply -f allow-client-dns.yaml
```

Important points:

- `namespaceSelector` and `podSelector` in **the same** `to` element are
  combined with an AND: destination in the `kube-system` namespace **and** Pod
  carrying `k8s-app=kube-dns`. Two separate elements in the `to` list
  would be combined with an OR.
- Since Kubernetes 1.21, every namespace automatically receives the label
  `kubernetes.io/metadata.name: <name>`. You can also put a dedicated label on
  `kube-system` and use it.
- You must allow UDP **and** TCP on port 53: resolution mostly uses
  UDP, TCP being used for truncated responses and zone transfers.

### 3. Do not touch the rest

- `default-deny` must stay in place: authorizations are added, they do not
  replace the deny policy.
- Change nothing in `cka-t10-blocked`: the absence of an authorization rule
  is precisely what isolates it.
- Do not modify the `api` Deployment.

## Verification

```bash
# client: DNS then HTTP
kubectl -n cka-t10-app exec client -- \
  nslookup api.cka-t10-app.svc.cluster.local
kubectl -n cka-t10-app exec client -- \
  wget -q -O - http://api.cka-t10-app.svc.cluster.local/

# admin: DNS then HTTP
kubectl -n cka-t10-admin exec admin -- \
  nslookup api.cka-t10-app.svc.cluster.local
kubectl -n cka-t10-admin exec admin -- \
  wget -q -O - http://api.cka-t10-app.svc.cluster.local/

# blocked: must fail
kubectl -n cka-t10-blocked exec blocked -- \
  wget -q -O - -T 3 http://api.cka-t10-app.svc.cluster.local/
```

Expected: `client` and `admin` return `api`, `blocked` returns a connection
error or a timeout. The validator also checks that `default-deny` is
still present and covers Ingress and Egress.

## Why this is realistic

- DNS is Egress traffic to `kube-system`. An Egress `default-deny`
  policy that allows an application but forgets port 53 produces exactly
  this symptom: the application "can no longer find" its Service without any HTTP
  rule being involved.
- A `namespaceSelector` matches the labels of the Namespace, not its name. An
  unlabeled namespace is silently excluded, which is a very frequent
  configuration mistake.
- NetworkPolicies are additive and unordered: the right method is to
  reason as a source → destination → port matrix, keeping a default deny
  policy and adding only the approved flows.
- The isolation of `blocked` relies on the absence of authorization, not on an
  explicit deny rule: this is the default Kubernetes model.
