# Solution — Volume binding

> Read this after attempting the exercise.

## Symptom

The `writer` Deployment remains blocked: its Pod is `Pending` and never
starts. The `data` PVC is not `Bound`, even though the `data-pv` PV exists and is
available.

## Diagnosis

### 1. Status of the storage objects

```bash
kubectl -n cka-t11 get pods
kubectl -n cka-t11 get pvc data
kubectl get pv data-pv
```

We observe a `Pending` PVC and an `Available` PV. The capacity requested by the
PVC does not match that of the PV:

```bash
kubectl -n cka-t11 get pvc data -o jsonpath='{.spec.resources.requests.storage}'; echo
kubectl get pv data-pv -o jsonpath='{.spec.capacity.storage}'; echo
```

The PVC requests `2Gi`, the PV only offers `1Gi`. A PVC can only bind to a PV
whose capacity is **greater than or equal to** the request; the PV therefore remains
`Available` and the PVC `Pending`.

```bash
kubectl -n cka-t11 describe pvc data
```

The events mention the absence of a matching volume (for example
`no volume plugin matched` / `waiting for a volume to be created` or an
insufficient capacity).

### 2. Why the Pod remains Pending

```bash
kubectl -n cka-t11 describe pod <writer-pod>
kubectl -n cka-t11 get deployment writer \
  -o jsonpath='{.spec.template.spec.nodeSelector}'; echo
```

The Pod combines two causes:

- its PVC is not bound (`pod has unbound immediate PersistentVolumeClaims`);
- the template imposes `nodeSelector: disk: ssd`, and no node carries this
  label (`node(s) didn't match Pod's node affinity/selector`).

Both must therefore be fixed, otherwise the Pod will remain Pending even after the
volume is bound.

### 3. The local volume

```bash
kubectl get pv data-pv -o yaml
```

The PV is of type `local` with a `nodeAffinity` on
`kubernetes.io/hostname: <node>`. This constraint is carried by the PV: the
scheduler will only place the Pod on this precise node, the one that contains the
`/mnt/cka-t11` directory.

## Fix

### 1. Recreate the PVC with a compatible size

A PVC's `requests` are immutable: you cannot reduce `2Gi` to `1Gi`
with a simple `edit` or `patch`. Since the PVC is not bound and the application
has not written anything yet, it can be deleted safely and recreated:

```bash
kubectl -n cka-t11 delete pvc data
```

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data
  namespace: cka-t11
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: manual
  resources:
    requests:
      storage: 1Gi
```

```bash
kubectl apply -f pvc.yaml
```

The PVC must then bind to the `data-pv` PV (`manual`, `ReadWriteOnce`, 1Gi).

### 2. Remove the invalid nodeSelector

The `nodeSelector: disk=ssd` does not match any node and is not necessary:
it is the `nodeAffinity` of the local PV that must decide the placement.

```bash
kubectl -n cka-t11 patch deployment writer --type=json \
  -p='[{"op": "remove", "path": "/spec/template/spec/nodeSelector"}]'
```

Or by editing the Deployment:

```bash
kubectl -n cka-t11 edit deployment writer
# remove the two lines:
#     nodeSelector:
#       disk: ssd
```

The template change creates a new ReplicaSet and a new Pod.

> Accepted alternative: label the target node with `disk=ssd`
> (`kubectl label node "$(cat node.txt)" disk=ssd`). The Pod would then be
> schedulable, and the PV's `nodeAffinity` would force it onto this
> same node anyway. Removing the selector is however cleaner, since it
> expresses no real constraint.

### 3. What not to do

- Do not create a larger PV: the validator checks that `data-pv` keeps
  its `1Gi` capacity and remains bound to the `data` PVC.
- Do not delete `data-pv` or modify its capacity, its class, its local
  path or its `nodeAffinity`.
- Do not switch the PVC to `ReadWriteMany` or change the storage class: the
  binding with this static PV would fail.

## Verification

```bash
kubectl get pv data-pv
kubectl -n cka-t11 get pvc data
kubectl -n cka-t11 get pods -o wide
kubectl -n cka-t11 exec deploy/writer -- cat /data/ready
```

Expected:

- `data-pv` is `Bound`, `claimRef` points to `cka-t11/data`, capacity `1Gi`;
- the `data` PVC is `Bound`;
- the `writer` Pod is `Running` on the node indicated in `node.txt`;
- `cat /data/ready` prints `ready`.

## Why this is realistic

- A PVC only binds to a PV of sufficient capacity, with the same storage
  class and a compatible access mode. A request that is too large leaves the PVC
  `Pending` without a dramatic error.
- A PVC's requests are immutable (only an increase is possible, and
  only if the StorageClass allows it). On a static `manual` PV, the
  only solution is to recreate the PVC.
- A wrong `nodeSelector` and a local volume `nodeAffinity` are two
  independent placement constraints: the scheduler must satisfy
  both. A `local` volume only makes sense on the node that actually hosts the
  data, hence the mandatory `nodeAffinity`.
- In production, creating a PVC larger than the existing PV or a
  forgotten `nodeSelector` after a migration are frequent causes of `Pending`
  Pods; `describe pvc` and `describe pod` provide the two complementary pieces of
  information.
