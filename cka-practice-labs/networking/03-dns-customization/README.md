# Cluster DNS customization

**Level 1 · 7 minutes · 50 points · Environment: both**

Namespace `cka-n03` contains:

- a Deployment `backend` (1 replica, `nginx:1.27-alpine`) and a Service
  `backend` (`ClusterIP`, port 80);
- a Pod `client` (`busybox:1.36`).

The cluster runs CoreDNS. Today, the hostname `api.internal.` does not resolve
inside the cluster.

## Task

Make the hostname `api.internal.` resolve to the ClusterIP of Service
`backend` for every Pod in the cluster, by customizing the cluster DNS
configuration.

Requirements:

1. Queries for `api.internal.` (with the trailing dot) must return the
   ClusterIP of `cka-n03/backend`.
2. The change must apply cluster-wide, not only to Pod `client`.
3. Existing cluster DNS must keep working: for example,
   `kubernetes.default.svc.cluster.local` must still resolve from `client`.
4. CoreDNS must stay healthy (all CoreDNS Pods Ready).
5. Do not create a Service or a Pod named `api`.
6. Do not use `/etc/hosts`, `hostAliases`, or any per-Pod configuration.
7. Do not modify the `backend` Deployment/Service or the `client` Pod.

Only the Kubernetes documentation may be used.

## Prerequisites

- Kubernetes 1.27 or later with the CoreDNS addon.
- Permission to read and edit the `kube-system/coredns` ConfigMap. The change
  affects DNS for the whole cluster.
- Images `nginx:1.27-alpine` and `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
