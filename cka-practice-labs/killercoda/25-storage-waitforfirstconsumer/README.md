# Exercise 25 — Storage with WaitForFirstConsumer Binding

**Environment: both · ~15 minutes**

## Tasks

1. Create a namespace called `exercise-25`.
2. Create a StorageClass named `cka25-local-storage` with:
   - Provisioner: `kubernetes.io/no-provisioner`
   - Volume binding mode: `WaitForFirstConsumer`
3. Create a PersistentVolume named `cka25-local-pv-1` with:
   - Capacity: `1Gi`
   - Access mode: `ReadWriteOnce`
   - StorageClass: `cka25-local-storage`
   - Local path: `/tmp/cka25-pv` on a node
   - `nodeAffinity` matching that node's `kubernetes.io/hostname` label
4. Create the local path `/tmp/cka25-pv` on that node.
5. Create a PersistentVolumeClaim named `local-pvc` in `exercise-25` with:
   - Request: `1Gi`
   - Access mode: `ReadWriteOnce`
   - StorageClass: `cka25-local-storage`
6. Observe that the PVC remains `Pending`.
7. Create a Pod named `storage-consumer` in `exercise-25` using image `busybox:1.36` and mounting the PVC at `/data`.
8. Observe that the PVC becomes `Bound` and the Pod is scheduled on the node that holds the PV.
9. Write `test data` to `/data/test.txt` and verify the content.

## Verify

```bash
k get pvc -n exercise-25
k get pod storage-consumer -n exercise-25
k exec storage-consumer -n exercise-25 -- cat /data/test.txt
```

## Cleanup

```bash
bash reset.sh
```
