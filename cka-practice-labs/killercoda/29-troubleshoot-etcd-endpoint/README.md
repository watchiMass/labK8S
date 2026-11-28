# Exercise 29 — Troubleshoot a Broken Cluster (Incorrect etcd Endpoint)

**Environment: kubeadm-VMs · ~15 minutes**

> **Destructive:** temporarily breaks the kube-apiserver manifest; reset restores the backup.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- A disposable kubeadm control-plane node with `kubectl`, `sudo`, and `crictl`.
- Run `bash setup.sh` on the control-plane node. It backs up the kube-apiserver manifest and changes the etcd client port to `2380`.
- Run `bash reset.sh` to restore the original manifest.

## Tasks

1. The API server does not start.
2. Check the kube-apiserver Pod logs.
3. Find the incorrect etcd endpoint IP or port.
4. Edit `/etc/kubernetes/manifests/kube-apiserver.yaml`.
5. Correct the `--etcd-servers=` value.
6. Verify the endpoint matches `/etc/kubernetes/manifests/etcd.yaml`.
7. Wait for the API server to restart.
8. Verify the cluster is healthy:
   - `k get nodes` works.
   - `k get pods -A` works.
   - The kube-apiserver Pod is `Running`.

## Verify

```bash
k logs -n kube-system kube-apiserver-<node-name> | tail -20
k get pod -n kube-system kube-apiserver-<node-name>
k get nodes
k get pods -A
```

## Cleanup

```bash
bash reset.sh
```
