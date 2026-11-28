# Solution — Maintenance of a worker

> Read this after attempting the exercise.

## Symptom

There is no outage: the cluster and the application are healthy. The objective
is a planned operations task. The worker named in `node.txt` must
be taken out of service (hardware maintenance, system update, etc.)
without interrupting the application: `web` must stay at 4/4 Ready.

## Diagnosis

Identify the node and its current state:

```bash
NODE=$(cat node.txt)
kubectl get nodes
kubectl get pods -n cka-a03 -o wide
kubectl -n cka-a03 get deployment web
```

Check the distribution before the operation:

```bash
kubectl -n cka-a03 get pods -l app=web \
  -o custom-columns=NAME:.metadata.name,NODE:.spec.nodeName,READY:.status.containerStatuses[0].ready
```

With the `topologySpreadConstraints` (maxSkew 1 on `kubernetes.io/hostname`,
`DoNotSchedule`) and two workers, the 4 Pods are distributed 2/2. After the
drain, the 4 Pods move onto the remaining worker: the scheduler excludes
non-schedulable nodes from the topology domains, so the constraint remains
satisfiable.

## Fix

### 1. Cordon the worker

```bash
kubectl cordon "$NODE"
```

`cordon` marks the Node with `spec.unschedulable: true`. Existing Pods
keep running; only new placements are refused.

### 2. Drain the worker

```bash
kubectl drain "$NODE" \
  --ignore-daemonsets \
  --delete-emptydir-data
```

- `drain` **evicts** the Pods via the eviction API (`Eviction`), which
  respects PodDisruptionBudgets. It is not a brutal `delete`:
  with a PDB, the eviction waits until the budget allows it.
- `--ignore-daemonsets` is mandatory when DaemonSets exist
  (`kube-proxy`, CNI, etc.): their Pods cannot be moved and
  `drain` refuses to continue without this flag. The DaemonSet Pods stay
  on the node.
- `--delete-emptydir-data` allows evicting Pods that use
  `emptyDir` volumes (the data in these volumes is lost, which is
  expected for an ephemeral Pod).
- If a Pod is not controlled by any controller (a "bare" Pod), `drain` stops
  and asks for `--force`. There is none here.
- There is **no PDB** in this exercise: the eviction is not blocked.

### 3. Check the rescheduling

```bash
kubectl get nodes
kubectl -n cka-a03 get pods -l app=web -o wide
kubectl -n cka-a03 rollout status deployment/web
```

The node must be `SchedulingDisabled`, the 4 Pods `Running` on the other
worker, and the Deployment 4/4 Ready.

### 4. At the end of maintenance: uncordon

```bash
kubectl uncordon "$NODE"
```

`uncordon` sets `spec.unschedulable` back to `false`; the node becomes eligible
again and Pods can return during future placements. **This exercise
asks you to leave the node under maintenance**: do not run `uncordon` before
validation. It is `reset.sh` that will do it.

## Verification

```bash
NODE=$(cat node.txt)
kubectl get node "$NODE" -o jsonpath='{.spec.unschedulable}'; echo   # true
kubectl -n cka-a03 get pods -o wide                                  # no Pod on $NODE
kubectl -n cka-a03 get deployment web                                # 4/4 READY
```

The validator checks exactly: unschedulable node, no Pod of
`cka-a03` on this node, Deployment still at 4 replicas of `nginx:1.27-alpine`
with 4 replicas ready, and the 4 Pods on other nodes.

## Why this is realistic

- Node maintenance is a common operation: `cordon` then `drain`
  is the standard sequence, followed by `uncordon` once the node is back
  in service.
- `drain` relies on the eviction API, not on a direct deletion: that is
  what allows PDBs to protect availability. Without a PDB, the application
  can briefly lose replicas; with a well-tuned PDB, the drain
  waits.
- DaemonSets are special: their Pods are tied to the node and cannot
  be rescheduled; that is why `--ignore-daemonsets` is necessary.
- The topology constraint here guarantees that the application stays available
  despite the loss of a worker, provided you do not reduce the replicas or
  change the image.
