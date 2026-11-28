# MariaDB Persistent Volume

**Environment: both · ~15 minutes**

> Installs the local-path provisioner if needed; hostPath data is node-local.

A MariaDB Deployment in the `mariadb` namespace was deleted. It used persistent storage. Recreate the Deployment while preserving the data by reusing the available PersistentVolume.

## Lab Requirements

- A disposable cluster with a default StorageClass (installed by `setup.sh` if
  missing). A single node keeps the hostPath data on the same node; on the
  3-node lab the PVC still binds and the Deployment runs, but the data is local
  to whichever node hosted the first Pod.
- One PersistentVolume is already available for reuse.

## Tasks

1. Create a PersistentVolumeClaim named `mariadb` in the `mariadb` namespace with:
   - Access mode: `ReadWriteOnce`
   - Storage: `250Mi`
2. Edit `~/mariadb-deploy.yaml` so the Deployment uses the new PVC.
3. Apply the updated Deployment.
4. Ensure the MariaDB Deployment is running and stable.

## Cleanup

```bash
bash reset.sh
```
