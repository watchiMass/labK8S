# Name resolution

**Level 2 · 10 minutes · 85 points · Environment: both**

Namespace `cka-t08` contains:

- Deployment `web` (2 replicas, `nginx:1.27-alpine`) and Service `web`
  (`ClusterIP`, port 80);
- Pod `client` (`busybox:1.36`), used to test connectivity.

Pods in the cluster can no longer resolve Service names. For example, from
`client`:

```bash
nslookup web.cka-t08.svc.cluster.local
```

fails, while the `web` Pods themselves are Running and Ready.

## Task

Restore in-cluster DNS resolution.

Requirements:

1. CoreDNS must be Running and Ready in namespace `kube-system`.
2. From Pod `client`, `nslookup web.cka-t08.svc.cluster.local` must return the
   ClusterIP of Service `web`.
3. From Pod `client`, `nslookup kubernetes.default.svc.cluster.local` must
   succeed.
4. Service `web` must keep publishing its 2 `web` Pods as ready endpoints.
5. Do not modify Deployment `web`, Service `web`, or Pod `client`.

Only the Kubernetes documentation may be used.

## Prerequisites

- CoreDNS deployed by kubeadm (ConfigMap `coredns` in `kube-system`).
- Images `nginx:1.27-alpine` and `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
