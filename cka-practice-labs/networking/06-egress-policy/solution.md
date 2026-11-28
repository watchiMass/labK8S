# Solution — Egress policy

> Read this after attempting the exercise.

## Symptom

The `client` Pod can reach neither the `api` Service, nor DNS, nor the external
IP `1.1.1.1`. The `default-deny-egress` NetworkPolicy in `cka-n06` blocks all
outbound traffic: as soon as an `Egress` policy selects a Pod, only the
explicitly allowed rules pass.

## Diagnosis

```bash
kubectl -n cka-n06 get networkpolicy
kubectl -n cka-n06 describe networkpolicy default-deny-egress
kubectl -n cka-n06 exec client -- nslookup api.cka-n06-target.svc.cluster.local
kubectl -n cka-n06 exec client -- wget -qO- -T 3 http://api.cka-n06-target.svc.cluster.local/
kubectl -n cka-n06 exec client -- sh -c \
  "printf 'GET / HTTP/1.0\r\nHost: 1.1.1.1\r\n\r\n' | nc -w 5 1.1.1.1 80"
```

The first three fail (DNS, HTTP, TCP connection). Without the policy,
`1.1.1.1:80` responds and `api` is reachable.

## Fix

A single NetworkPolicy can add multiple `egress` rules; the rules from
several policies that select the same Pod are **additive**.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: client-egress
  namespace: cka-n06
spec:
  podSelector:
    matchLabels:
      app: client
  policyTypes:
    - Egress
  egress:
    # 1. Cluster DNS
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
    # 2. api Service by selectors
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n06-target
          podSelector:
            matchLabels:
              app: api
      ports:
        - protocol: TCP
          port: 5678
    # 3. Allowed external IP
    - to:
        - ipBlock:
            cidr: 1.1.1.1/32
      ports:
        - protocol: TCP
          port: 80
```

```bash
kubectl apply -f client-egress.yaml
```

## Verification

```bash
kubectl -n cka-n06 exec client -- nslookup api.cka-n06-target.svc.cluster.local
kubectl -n cka-n06 exec client -- wget -qO- http://api.cka-n06-target.svc.cluster.local/
kubectl -n cka-n06 exec client -- sh -c \
  "printf 'GET / HTTP/1.0\r\nHost: 1.1.1.1\r\n\r\n' | nc -w 5 1.1.1.1 80"
kubectl -n cka-n06 exec client -- sh -c \
  "printf 'GET / HTTP/1.0\r\nHost: 1.0.0.1\r\n\r\n' | nc -w 5 1.0.0.1 80"
```

The third command prints an `HTTP/1.1 301` line (or `HTTP/1.0 301`):
TCP/80 to 1.1.1.1 is allowed. The fourth returns nothing: 1.0.0.1 is
blocked by the default-deny. The `default-deny-egress` policy must still
exist.

## Why this is realistic

- **DNS is egress traffic**: without a rule to `kube-dns` on UDP/TCP 53,
  even Service names will not resolve. This is the most
  common mistake with a default-deny egress.
- **`ipBlock` is for external addresses** (a third-party API, a database outside
  the cluster, a partner's CIDR range). Cilium applies `ipBlock` to out-of-cluster
  traffic; for a Pod in the cluster, you use endpoint/identity selectors. The
  exercise therefore distinguishes between the two
  mechanisms.
- **`nc` rather than `wget`**: `1.1.1.1:80` responds with an HTTP redirect
  to HTTPS. `wget` would follow the redirect to port 443 (not allowed) and
  give a false negative. `nc` reads the status line and proves that only
  port 80 was opened.
- The `/32` limits the allowance to a single address; `1.0.0.1` remains blocked
  by the default-deny.
- Rules from several policies are cumulative: keeping
  `default-deny-egress` and adding an allow policy is the right
  approach. Deleting the default-deny would "solve" the exercise but
  open all traffic, which the validator detects.
