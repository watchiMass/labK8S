# Exercise 07 — StatefulSet Deployment

**Environment: both · ~18 minutes**

> Installs the local-path provisioner if no default StorageClass exists.

## Lab Requirements

- A default dynamic StorageClass capable of provisioning 1Gi volumes.
- Run `bash setup.sh` to verify the cluster and the default StorageClass.

## Tasks

1. In the `default` namespace, create a headless Service named `mysql` that selects Pods with `app=mysql`.
2. Create a StatefulSet named `mysql` in `default` with:
   - 3 replicas
   - Selector and Pod template label `app=mysql`
   - Image `nginx:1.28`
   - `serviceName: mysql`
   - A `volumeClaimTemplates` entry named `data` requesting 1Gi
3. Verify the Pods start in order (`mysql-0`, then `mysql-1`, then `mysql-2`).
4. Verify each Pod has a PersistentVolumeClaim attached.
5. Delete `mysql-1` and verify it is recreated with the same name and storage.
6. Scale the StatefulSet to 1 replica and back to 3.
7. Delete the StatefulSet, verify its PVCs remain, then recreate the StatefulSet with 3 replicas.

## Cleanup

```bash
bash reset.sh
```
