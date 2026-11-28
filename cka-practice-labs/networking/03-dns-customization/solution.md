# Solution — Cluster DNS Customization

> Read this after attempting the exercise.

## Symptom

From the `client` Pod:

```bash
kubectl -n cka-n03 exec client -- nslookup api.internal.
```

it returns `NXDOMAIN` (or `can't resolve`), while the usual Kubernetes
names work:

```bash
kubectl -n cka-n03 exec client -- \
  nslookup kubernetes.default.svc.cluster.local
```

The `backend` Service exists and responds internally, but no `api.internal.`
DNS name is associated with it.

## Diagnosis

### 1. Verify that the problem is indeed on the DNS side

```bash
kubectl -n cka-n03 get deployment,service,endpointslices
kubectl -n cka-n03 exec client -- cat /etc/resolv.conf
```

The `client` Pod uses CoreDNS as its DNS server:

```text
nameserver 10.96.0.10
search cka-n03.svc.cluster.local svc.cluster.local cluster.local
options ndots:5
```

`backend` does have endpoints. The name `api.internal.` simply does not exist
in any zone known to CoreDNS.

### 2. Inspect the CoreDNS configuration

```bash
kubectl -n kube-system get configmap coredns -o yaml
kubectl -n kube-system get pods -l k8s-app=kube-dns
```

The Corefile contains only one server block, `.:53`, with the standard plugins
(`kubernetes`, `forward`, `cache`, etc.). No rule handles
`api.internal.`, so the request reaches `forward` and leaves to the node's
resolver, which does not know this private name.

### 3. Understand the key point: the trailing dot

The requested name is `api.internal.` **with a trailing dot**, i.e. an absolute
name (FQDN). Without this dot, the Pod's resolver applies the `search` list and
`ndots:5`: `api.internal` (2 dots, fewer than `ndots:5`) would first be
tried as `api.internal.cka-n03.svc.cluster.local`, then
`api.internal.svc.cluster.local`, etc. That is why the statement requires the
trailing dot: the query arrives at CoreDNS as-is in the form
`api.internal.`.

## Fix

Add a `rewrite` rule in the `.:53` server block of the Corefile:

```text
.:53 {
    errors
    health {
        lameduck 5s
    }
    ready
    kubernetes cluster.local in-addr.arpa ip6.arpa {
        pods insecure
        fallthrough in-addr.arpa ip6.arpa
        ttl 30
    }
    rewrite name exact api.internal. backend.cka-n03.svc.cluster.local.
    prometheus :9153
    forward . /etc/resolv.conf
    cache 30
    loop
    reload
    loadbalance
}
```

The essential line is:

```text
rewrite name exact api.internal. backend.cka-n03.svc.cluster.local.
```

Syntax details:

- `rewrite` is the query-rewriting plugin;
- `name` indicates that we are rewriting the question name;
- `exact` enforces a strict match, with no regular expression or
  suffix. `api.internal.` (with the dot) matches only that exact FQDN;
- the target `backend.cka-n03.svc.cluster.local.` is an absolute FQDN (trailing
  dot) that the `kubernetes` plugin knows how to resolve to the ClusterIP of the
  `backend` Service;
- the trailing dot on both sides is essential: without it, the rule would not
  match the absolute name received, or the target would be interpreted as
  a relative name.

The textual order of the plugins in the block is not the execution order:
CoreDNS follows the order of its `plugin.cfg`. `rewrite` is executed there
before `kubernetes`, so the query is rewritten and then resolved by the
cluster zone. By default, the plugin also rewrites the name in the response,
so the client always sees `api.internal.` with the Service IP.

### Apply

```bash
kubectl -n kube-system edit configmap coredns
```

Add the line, save, then reload CoreDNS:

```bash
kubectl -n kube-system rollout restart deployment/coredns
kubectl -n kube-system rollout status deployment/coredns --timeout=120s
```

The `reload` plugin watches the mounted file and reloads the configuration,
but an explicit restart guarantees that all Pods have the new
version and avoids transient states.

### Alternatives

- `hosts` plugin:

  ```text
  hosts {
      10.96.123.45 api.internal
      fallthrough
  }
  ```

  This works but **hardcodes the IP**: if the `backend` ClusterIP changes (the
  Service is recreated), the name points to a dead address. The `rewrite` rule
  remains dynamic.

- `template` plugin: responds directly with an A value, but here too you must
  know the IP in advance.

The `rewrite` solution is preferred because it delegates resolution to the
`kubernetes` plugin and automatically follows the Service's ClusterIP.

## Verification

```bash
kubectl -n cka-n03 get service backend -o jsonpath='{.spec.clusterIP}'; echo

kubectl -n cka-n03 exec client -- nslookup api.internal.
kubectl -n cka-n03 exec client -- \
  nslookup kubernetes.default.svc.cluster.local

kubectl -n kube-system get deployment coredns
```

Expected:

- `nslookup api.internal.` shows `Address: <backend ClusterIP>`;
- existing Kubernetes names continue to resolve;
- CoreDNS is `Ready` (all replicas).

## Why this is realistic

- Companies often want a stable internal name (`api.internal`,
  `db.corp`, etc.) that does not depend on the namespace or the name of the
  Kubernetes Service, and that is identical across all environments.
- CoreDNS is the DNS entry point for all Pods: a rule in the
  ConfigMap applies to the whole cluster, without touching the applications.
- The trailing dot and `ndots` pitfall is very common: a rule
  `api.internal` without a dot may look correct but never match
  the actual queries.
- An error in the Corefile can break all DNS in the cluster; you must
  always check `kubernetes.default.svc.cluster.local` after modification
  and know how to revert to the backup (`coredns-corefile.orig`).
