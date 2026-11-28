# Solution — Storage: PV, PVC, and StorageClass

## Root cause / approach

A PV is a cluster-wide resource; a PVC is a namespaced request bound by capacity, access mode, and StorageClass. With `storageClassName: manual` and no provisioner, binding is static. `Retain` keeps the data after the PVC is deleted, which moves the PV to `Released`.

## Steps

```bash
kubectl create namespace exercise-12

cat > storage-lab.yaml <<'EOF'
apiVersion: v1
kind: PersistentVolume
metadata: {name: my-pv}
spec:
  capacity: {storage: 1Gi}
  accessModes: ["ReadWriteOnce"]
  storageClassName: manual
  persistentVolumeReclaimPolicy: Retain
  hostPath: {path: /data/exercise-12, type: DirectoryOrCreate}
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: my-pvc, namespace: exercise-12}
spec:
  accessModes: ["ReadWriteOnce"]
  storageClassName: manual
  resources: {requests: {storage: 500Mi}}
---
apiVersion: v1
kind: Pod
metadata: {name: storage-consumer, namespace: exercise-12}
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
    volumeMounts: [{name: data, mountPath: /data}]
  volumes:
  - name: data
    persistentVolumeClaim: {claimName: my-pvc}
EOF

kubectl apply -f storage-lab.yaml
kubectl wait --for=condition=Ready pod/storage-consumer -n exercise-12 --timeout=90s
kubectl exec storage-consumer -n exercise-12 -- sh -c 'echo hello > /data/test.txt'

kubectl delete pod storage-consumer -n exercise-12
kubectl apply -f storage-lab.yaml      # recreates the Pod with the same PVC
kubectl wait --for=condition=Ready pod/storage-consumer -n exercise-12 --timeout=90s
kubectl exec storage-consumer -n exercise-12 -- cat /data/test.txt

kubectl delete pod storage-consumer -n exercise-12
kubectl delete pvc my-pvc -n exercise-12
kubectl get pv my-pv                   # STATUS Released
```

## Verification

```bash
bash validate.sh
```

## Notes

- `validate.sh` passes either with the PVC `Bound` and a non-empty `/data/test.txt`, or after the PVC is deleted with the PV `Released`.
- `hostPath` is local to the node where the Pod is scheduled: on multi-node clusters the Pod must stay on the same node to find the data.
- `reset.sh` deletes the namespace and the PV but keeps `/data/exercise-12` on the node.
