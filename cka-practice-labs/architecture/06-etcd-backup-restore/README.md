# etcd snapshot and restore

**Level 2 · 12 minutes · 85 points · Environment: both**

The cluster is a kubeadm cluster with a stacked `etcd` static Pod. Namespace
`cka-a06` contains ConfigMap `restore-marker`, which represents data that must
survive a disaster-recovery drill.

## Task

Perform an etcd backup and an in-place restore of the cluster state.

Requirements:

1. Save an etcd snapshot to `etcd-backup.db` in this directory. Use the etcd
   client endpoint `https://127.0.0.1:2379` and the certificates under
   `/etc/kubernetes/pki/etcd/`.
2. Delete ConfigMap `restore-marker` from namespace `cka-a06` and check that it
   is gone.
3. Restore the snapshot into the running cluster. The etcd data used by the
   cluster must remain on the local disk of the control-plane node and etcd
   must keep running as a static Pod.
4. After the restore, namespace `cka-a06` and ConfigMap `restore-marker` must
   exist again, with `data.value` equal to `42`.
5. At the end, the `etcd` and `kube-apiserver` static Pods must be Ready and
   the API must answer `/readyz`.
6. `etcd-backup.db` must be a valid etcd snapshot that `etcdutl snapshot
   status` can read.
7. Do not recreate the cluster, and do not leave the API or etcd stopped.

The restore is cluster-wide: every object stored in etcd is replaced by the
state captured in the snapshot. Only the Kubernetes documentation may be used.

## Prerequisites

- A kubeadm control-plane node with the stacked `etcd` static Pod.
- Root or passwordless `sudo` on the control-plane node.
- `kubectl` configured against the cluster.
- `etcdctl` and `etcdutl` (`setup.sh` downloads them into the repository
  `tools/` directory when they are not installed; internet access is required
  on the first run).
- Enough free space under `/var/lib` for a second etcd data directory.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
