# Solution — WaitForFirstConsumer StorageClass and local PV

## Root cause / approach

A `local` PV is tied to a specific node through `nodeAffinity`. With `Immediate` binding, the PVC would bind without knowing the Pod's node and could make the Pod unschedulable. `WaitForFirstConsumer` delays binding until the scheduler has chosen a compatible node, then binds the PVC to that node's local PV.

## Steps

```bash
# Schedulable node + local directory (otherwise: ssh "$NODE" 'sudo mkdir -p /tmp/cka25-pv')
NODE=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}')
[[ -z "$NODE" ]] && NODE=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')
sudo mkdir -p /tmp/cka25-pv
kubectl create namespace exercise-25
kubectl apply -f - <<EOF
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata: {name: cka25-local-storage}
provisioner: kubernetes.io/no-provisioner
volumeBindingMode: WaitForFirstConsumer
---
apiVersion: v1
kind: PersistentVolume
metadata: {name: cka25-local-pv-1}
spec:
  storageClassName: cka25-local-storage
  capacity: {storage: 1Gi}
  accessModes: [ReadWriteOnce]
  local: {path: /tmp/cka25-pv}
  nodeAffinity:
    required: {nodeSelectorTerms: [{matchExpressions: [{key: kubernetes.io/hostname, operator: In, values: ["$NODE"]}]}]}
EOF
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: local-pvc, namespace: exercise-25}
spec:
  storageClassName: cka25-local-storage
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 1Gi}}
EOF
kubectl get pvc -n exercise-25   # Pending until a Pod consumes the PVC
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata: {name: storage-consumer, namespace: exercise-25}
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 3600"]
    volumeMounts: [{name: data, mountPath: /data}]
  volumes:
  - name: data
    persistentVolumeClaim: {claimName: local-pvc}
EOF
kubectl wait -n exercise-25 --for=condition=Ready pod/storage-consumer --timeout=90s
kubectl exec -n exercise-25 storage-consumer -- sh -c 'echo "test data" > /data/test.txt'
kubectl exec -n exercise-25 storage-consumer -- cat /data/test.txt
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator checks the `kubernetes.io/no-provisioner` provisioner, `WaitForFirstConsumer`, the `1Gi` PV on `/tmp/cka25-pv` with `nodeAffinity`, the `Bound` PVC, and the exact `test data` content; `reset.sh` does not delete `/tmp/cka25-pv`.
