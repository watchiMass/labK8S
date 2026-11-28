# Solution — Name resolution

> Read this after attempting the exercise.

## Symptom

Pods no longer resolve cluster Service names. From `client`:

```bash
kubectl -n cka-t08 exec client -- nslookup web.cka-t08.svc.cluster.local
```

returns an error (`server can't find ...: NXDOMAIN`, `SERVFAIL` or a
timeout), even though the `web` Pods are `Running` and `Ready` and the Service
has endpoints.

## Diagnosis

### 1. Check CoreDNS

```bash
kubectl -n kube-system get pods -l k8s-app=kube-dns
kubectl -n kube-system logs -l k8s-app=kube-dns --tail=50
```

The CoreDNS Pods are running and `Ready`. The logs show no plugin error,
but requests for `cluster.local` are forwarded upstream instead of
being handled locally.

### 2. Inspect the configuration (Corefile)

```bash
kubectl -n kube-system get configmap coredns -o yaml
```

The `kubernetes` block has disappeared from the Corefile. A healthy Corefile contains:

```
kubernetes cluster.local in-addr.arpa ip6.arpa {
   pods insecure
   fallthrough in-addr.arpa ip6.arpa
   ttl 30
}
```

Without this plugin, CoreDNS no longer knows the `cluster.local` zone: requests
for `*.svc.cluster.local` go to the node's upstream resolver, which does not know
these names, hence `NXDOMAIN`/timeout. External names keep
working, because `forward . /etc/resolv.conf` is still present.

### 3. Understand the plugin order

In the `.:53 { ... }` server block, the order matters: `kubernetes`
must be present before `forward`. The `kubernetes` plugin answers for the
`cluster.local` zone (and the reverse zones), and `fallthrough` lets the
other names pass to the rest of the chain (then `forward`).

## Fix

Restore the block in the `coredns` ConfigMap, then reload CoreDNS.

```bash
kubectl -n kube-system edit configmap coredns
```

Re-insert the `kubernetes ... { ... }` block in the `.:53` block, for example
right after `ready`:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: coredns
  namespace: kube-system
data:
  Corefile: |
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
        prometheus :9153
        forward . /etc/resolv.conf
        cache 30
        loop
        reload
        loadbalance
    }
```

Force it to take effect (the `reload` plugin reloads the Corefile, but an
immediate restart is simpler):

```bash
kubectl -n kube-system rollout restart deployment/coredns
kubectl -n kube-system rollout status deployment/coredns
```

## Verification

```bash
kubectl -n cka-t08 exec client -- nslookup web.cka-t08.svc.cluster.local
kubectl -n cka-t08 exec client -- nslookup kubernetes.default.svc.cluster.local
```

The first command must show the `ClusterIP` address of the `web` Service
(`kubectl -n cka-t08 get svc web`), the second the address of the
`kubernetes` Service (usually `10.96.0.1`).

## Why this is realistic

- CoreDNS is the cluster DNS; its configuration is a simple ConfigMap.
  An unfortunate edit (or an automated patch) that removes the `kubernetes`
  block breaks the resolution of all Services, without touching the
  workloads or the network.
- The symptom is identical to a DNS NetworkPolicy or kube-proxy problem,
  hence the value of starting with the CoreDNS logs and the Corefile.
- The `kubernetes` block only handles the cluster zone. External names go
  through `forward`, which explains why the Internet keeps working.
