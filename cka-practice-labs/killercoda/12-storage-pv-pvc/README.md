# Exercise 12 — Storage: PV, PVC, and StorageClass

**Environment: both · ~12 minutes**

## Tasks

1. Create a namespace called `exercise-12`.
2. Create a PersistentVolume named `my-pv` with:
   - Capacity: `1Gi`
   - Access mode: `ReadWriteOnce`
   - StorageClass: `manual`
   - `hostPath: /data/exercise-12` with `type: DirectoryOrCreate`
   - Reclaim policy: `Retain`
3. Create a PersistentVolumeClaim named `my-pvc` in `exercise-12` with:
   - Request: `500Mi`
   - Access mode: `ReadWriteOnce`
   - StorageClass: `manual`
4. Create a Pod named `storage-consumer` in `exercise-12` that mounts `my-pvc` at `/data`.
5. Verify the PVC is `Bound` and the Pod is `Running`.
6. Write `hello` to `/data/test.txt` from inside the Pod.
7. Delete the Pod, recreate it with the same name and PVC, and verify the file persists.
8. Delete the Pod and the PVC, then verify the PV status is `Released`.

## Cleanup

```bash
bash reset.sh
```
