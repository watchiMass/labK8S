# StorageClass

**Environment: both · ~12 minutes**

> Installs the local-path provisioner if the cluster has no StorageClass.

## Tasks

1. Create a StorageClass named `local-storage` with provisioner `rancher.io/local-path` and `volumeBindingMode: WaitForFirstConsumer`. Do not make it the default yet.
2. Patch the StorageClass to make it the default.
3. Ensure `local-storage` is the only default StorageClass.

Do not modify any existing Deployments or PersistentVolumeClaims.

## Cleanup

```bash
bash reset.sh
```
