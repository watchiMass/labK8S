# Control-plane outage

**Level 3 · 15 minutes · 120 points · Environment: both**

The `kube-apiserver` of this cluster has stopped responding. Any `kubectl`
command now fails with a connection error, for example:

```text
The connection to the server <address>:6443 was refused - did you specify the right host or port?
```

The API server runs as a static Pod on this control-plane node, managed by the
kubelet. Before the outage, namespace `cka-t07` already contained:

- ConfigMap `baseline` with `state=before-outage`;
- Deployment `probe` (1 replica, `busybox:1.36`, `sleep 3600`), scheduled and
  Running.

## Task

Bring the Kubernetes API back and preserve the existing cluster data.

Requirements:

1. The API server must answer `/readyz` again.
2. The `kube-apiserver` and `etcd` static Pods in `kube-system` must both be
   `Ready`.
3. Namespace `cka-t07`, ConfigMap `baseline` (still holding
   `state=before-outage`) and Deployment `probe` must still exist.
4. Deployment `probe` must be back to 1 ready replica.
5. Do not run `kubeadm reset`, do not re-initialise the node, and do not delete
   or recreate the etcd data.
6. Only the Kubernetes and kubeadm documentation may be used.

## Prerequisites

- A kubeadm control-plane node (`/etc/kubernetes/manifests` exists) with root or
  passwordless `sudo`.
- `crictl` (or `journalctl`) to inspect containers while the API is down.
- The `busybox:1.36` image must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
