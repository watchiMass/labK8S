# Solution — Scheduling stall

> Read this after attempting the exercise.

## Symptom

New Pods remain `Pending`. The `cka-t06/pending-app` Deployment
never gets a node even though the nodes are `Ready` and the rest of the
control plane responds normally to the API.

## Diagnosis

### 1. Is the scheduler alive?

```bash
kubectl -n kube-system get pods -l component=kube-scheduler -o wide
kubectl -n kube-system describe pod -l component=kube-scheduler
```

The static Pod `kube-scheduler-<node>` appears in `CrashLoopBackOff` (or
`Running` but `0/1 Ready`) and restarts continuously. The other components
(`kube-apiserver`, `etcd`, `kube-controller-manager`) are healthy: the problem
is therefore localized to the scheduler.

### 2. Read the container logs

```bash
kubectl -n kube-system logs -l component=kube-scheduler --tail=50
```

If the Pod restarts too quickly, go through the container runtime:

```bash
sudo crictl ps -a --name kube-scheduler
sudo crictl logs <container-id>
```

There we read an error such as:

```
Error: stat /etc/kubernetes/scheduler.conf.broken: no such file or directory
```

### 3. Inspect the static manifest

```bash
sudo grep -n -- '--kubeconfig' /etc/kubernetes/manifests/kube-scheduler.yaml
```

The flag has been replaced:

```yaml
- --kubeconfig=/etc/kubernetes/scheduler.conf.broken
```

whereas the actual file is `/etc/kubernetes/scheduler.conf`. The scheduler
therefore cannot contact the API and exits immediately.

## Fix

Put the correct path back in the static manifest:

```bash
sudo sed -i \
  's#--kubeconfig=/etc/kubernetes/scheduler.conf.broken#--kubeconfig=/etc/kubernetes/scheduler.conf#' \
  /etc/kubernetes/manifests/kube-scheduler.yaml
```

Or edit the file:

```bash
sudo vi /etc/kubernetes/manifests/kube-scheduler.yaml
# replace  --kubeconfig=/etc/kubernetes/scheduler.conf.broken
# with     --kubeconfig=/etc/kubernetes/scheduler.conf
```

No `kubectl apply` is needed: the kubelet watches the
`/etc/kubernetes/manifests` directory and recreates the static Pod as soon as the
manifest content changes. The new container starts with the correct kubeconfig.

If the `scheduler.conf` file had actually disappeared (to be checked with
`sudo ls -l /etc/kubernetes/scheduler.conf`), it could be regenerated with
`sudo kubeadm init phase kubeconfig scheduler` — this is not the case here.

## Verification

```bash
kubectl -n kube-system get pods -l component=kube-scheduler
kubectl -n cka-t06 get deployment pending-app
kubectl -n cka-t06 get pods -l app=pending-app -o wide
```

The scheduler must be `1/1 Running`, the Deployment `1/1 READY` and the Pod
`Running`, with a populated `NODE` column (it has indeed been scheduled).

## Why this is realistic

- The scheduler, apiserver, controller-manager and etcd are **static
  Pods**: their manifests live in `/etc/kubernetes/manifests` and the
  kubelet recreates them automatically. A typo in a flag is enough to
  break scheduling for the whole cluster.
- Since the scheduler no longer runs, no Pod receives a `nodeName`:
  all new Pods remain `Pending`, including those in other
  namespaces, even though the rest of the control plane is healthy.
- `kubectl delete pod` on a static Pod or `kubeadm reset` does not repair an
  erroneous manifest and can make the situation worse. Fixing the file is the
  minimal and sufficient repair.
