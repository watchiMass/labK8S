# Solution — Control-plane outage

> Read this after attempting the exercise.

## Symptom

Every `kubectl` command fails immediately:

```text
The connection to the server 192.168.56.10:6443 was refused - did you specify the right host or port?
```

The cluster is not lost: it is the API server that no longer starts. Since
`kubectl` goes through this API, you must first look at the node and the kubelet,
not the cluster.

## Diagnosis

### 1. The kubelet and the static containers

On the control-plane node, `kubectl` is unusable; we therefore inspect
the container runtime directly:

```bash
sudo crictl ps -a | grep -E 'kube-apiserver|etcd'
```

We see a `kube-apiserver` container in `Exited` state (or restarting in
a loop) while `etcd` is running. The container logs give the cause:

```bash
sudo crictl logs <kube-apiserver-container-id>
```

or, on the kubelet side:

```bash
sudo journalctl -u kubelet -n 200 --no-pager | grep -i apiserver
```

The logs contain an error such as:

```text
{"level":"fatal","msg":"failed to create listener: ..."}
{"level":"warn","msg":"... dial tcp 127.0.0.1:2378: connect: connection refused"}
{"level":"fatal","msg":"... couldn't connect to etcd ..."}
```

The API server tries to reach etcd on `127.0.0.1:2378`, whereas etcd listens
on `2379`.

### 2. The static manifest

The `kube-apiserver` Pod is not managed by a Deployment: it is a **static
Pod** read by the kubelet in `/etc/kubernetes/manifests`. We therefore inspect the
file:

```bash
sudo grep -n -- '--etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml
```

Result:

```text
- --etcd-servers=https://127.0.0.1:2378
```

The port has been replaced by `2378`; etcd does not listen on this port, so
the apiserver cannot start. This is the only fault: the binary, the
certificates and etcd are healthy.

## Fix

Correct the flag in the static manifest:

```bash
sudo sed -i \
  's#--etcd-servers=https://127.0.0.1:2378#--etcd-servers=https://127.0.0.1:2379#' \
  /etc/kubernetes/manifests/kube-apiserver.yaml
```

Or by editing the file:

```bash
sudo vi /etc/kubernetes/manifests/kube-apiserver.yaml
# replace 2378 with 2379
```

No `kubectl apply` or manual restart is needed: the kubelet
watches the manifests directory. As soon as the file changes, it recreates the
`kube-apiserver` container with the correct argument. You can follow the
restart with:

```bash
sudo crictl ps -a | grep kube-apiserver
sudo journalctl -u kubelet -f
```

A backup of the original manifest was placed by `setup.sh` in the
exercise directory (`kube-apiserver.yaml.orig`). Restoring it produces the
same result:

```bash
sudo cp kube-apiserver.yaml.orig /etc/kubernetes/manifests/kube-apiserver.yaml
```

but the point of the exercise is to identify and fix the faulty flag.

## Verification

```bash
kubectl get --raw=/readyz
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl -n kube-system get pods -l component=etcd

kubectl -n cka-t07 get configmap baseline -o jsonpath='{.data.state}'; echo
kubectl -n cka-t07 get deployment,pods
```

Expected:

- `/readyz` responds `ok`;
- the static Pods `kube-apiserver-<node>` and `etcd-<node>` are `Running` and
  `1/1 Ready`;
- the `baseline` ConfigMap still equals `state=before-outage`;
- the `probe` Deployment is `1/1` and its Pod is `Running`.

No data was lost because etcd was never stopped: it is only
the apiserver that could no longer connect to it.

## Why this is realistic

- A static Pod is created by the kubelet from a file in
  `/etc/kubernetes/manifests`. If the `--etcd-servers` argument is wrong,
  the apiserver restarts in a loop and the API disappears, while the node remains
  `Ready` and etcd continues to serve the data.
- The outage is "total" from the user's point of view (`kubectl` no
  longer responds), but it is local and reversible. It is a classic scenario
  of misconfiguring a control-plane component.
- `kubeadm reset` would be a very bad reaction: it stops the components,
  deletes the configurations and can destroy the etcd data and the
  certificates. Fixing the manifest is sufficient and non-destructive.
- `sudo systemctl restart kubelet` is not necessary here: the kubelet detects
  the manifest change on its own and recreates the static container.
