# Egress policy

**Level 2 · 10 minutes · 85 points · Environment: both**

Two namespaces are involved:

- `cka-n06` contains Pod `client` (busybox);
- `cka-n06-target` contains Deployment/Service `api` (`hashicorp/http-echo`,
  `-text=api`, Service port 80 → container port 5678).

Namespace `cka-n06` already contains NetworkPolicy `default-deny-egress`
(`policyTypes: [Egress]`, no rule). Pod `client` currently cannot reach
anything, including cluster DNS.

## Task

Create a NetworkPolicy in `cka-n06` that keeps the default-deny and allows
Pod `client` to reach only:

1. cluster DNS: UDP and TCP port 53 to the `kube-dns` Pods in `kube-system`;
2. Service `api` in `cka-n06-target` on container port 5678, using a
   namespace and Pod selector;
3. the external IP `1.1.1.1` on TCP port 80, using an `ipBlock` with a `/32`
   CIDR.

The external IP `1.0.0.1` on TCP port 80 must stay unreachable. Do not delete
the `default-deny-egress` policy and do not modify the workloads.

Verification from `client`:

```bash
nslookup api.cka-n06-target.svc.cluster.local
wget -qO- http://api.cka-n06-target.svc.cluster.local/
printf 'GET / HTTP/1.0\r\nHost: 1.1.1.1\r\n\r\n' | nc -w 5 1.1.1.1 80
printf 'GET / HTTP/1.0\r\nHost: 1.0.0.1\r\n\r\n' | nc -w 5 1.0.0.1 80
```

The first two commands return `api`; the third prints an HTTP status line
(1.1.1.1 answers over HTTP, typically with a redirect); the fourth must
produce no HTTP response.

Only the Kubernetes documentation may be used.

## Prerequisites

- A CNI plugin that enforces NetworkPolicy (Cilium or Calico). Flannel does
  not.
- Pods must have outbound access to `1.1.1.1:80` (public Internet).
- Images `hashicorp/http-echo:1.0` and `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
