# etcd Endpoint Fix

**Environment: kubeadm-VMs · ~15 minutes**

> **Destructive:** temporarily breaks the kube-apiserver manifest; reset restores the backup.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

After a cluster migration, the control-plane kube-apiserver does not start. Before the migration, etcd was external and highly available; after migration, the API server points to the etcd peer port `2380`.

## Lab Requirements

- A disposable kubeadm control-plane node.
- Run `bash setup.sh` on the control-plane node; `bash reset.sh` restores the original manifest.

## Task

Fix the kube-apiserver so it points to the correct etcd client endpoint.

## Cleanup

```bash
bash reset.sh
```
