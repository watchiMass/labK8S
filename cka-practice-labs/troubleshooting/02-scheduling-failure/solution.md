# Solution — Batch workload placement

> Read this after attempting the exercise.

## Symptom

The Pod of the `batch-worker` Deployment (`cka-t02` namespace) remains `Pending` and
the Deployment shows `0/1` ready replica. No container starts, even though
the image and the Pod itself are not a problem.

## Diagnosis

### 1. Observe the Pod and its events

```bash
NODE=$(cat node.txt)
kubectl -n cka-t02 get pods -o wide
kubectl -n cka-t02 describe pod -l app=batch-worker
```

The `Events` section contains a message such as:

```text
Warning  FailedScheduling  0/3 nodes are available:
1 node(s) had untolerated taint {dedicated: special}, 2 node(s) didn't match Pod's node affinity/selector.
```

The Pod is therefore not rejected by an attraction constraint
(`nodeSelector`/`nodeAffinity`) but by a **missing toleration** for a
taint.

### 2. Check the reserved node's taint

```bash
kubectl describe node "$NODE" | sed -n '/Taints/,/Unschedulable/p'
```

The node indeed carries:

```text
Taints: dedicated=special:NoSchedule
```

This taint means: "only accepts Pods that explicitly tolerate
`dedicated=special:NoSchedule`". It is the reservation of the node for batch
workloads; it must stay in place.

### 3. Check the Pod's specification

```bash
kubectl -n cka-t02 get deployment batch-worker \
  -o jsonpath='{.spec.template.spec.tolerations}'; echo
```

The Deployment declares no toleration for `dedicated=special` (on a
single-node environment, it only declares the control plane toleration).
The scheduler therefore refuses placement.

## Fix

Add a toleration to the Pod template, **without touching the node or the taint**.
The most readable way is to edit the Deployment:

```bash
kubectl -n cka-t02 edit deployment batch-worker
```

and add under `spec.template.spec`:

```yaml
      tolerations:
        - key: dedicated
          operator: Equal
          value: special
          effect: NoSchedule
```

On a single-node environment, the template already contains the control plane
toleration. You must **keep** this entry and add the new one, for
example:

```yaml
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
        - key: dedicated
          operator: Equal
          value: special
          effect: NoSchedule
```

The same change can be applied without interactive editing with a
merge patch that provides both tolerations (an extra toleration for
the control plane has no effect on a worker):

```bash
kubectl -n cka-t02 patch deployment batch-worker --type=merge -p '
spec:
  template:
    spec:
      tolerations:
        - key: dedicated
          operator: Equal
          value: special
          effect: NoSchedule
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
'
```

`operator: Equal` with `value: special` matches the taint
`dedicated=special` exactly. `effect: NoSchedule` must be specified: a toleration without
`effect` covers all effects, but stating it explicitly is clearer.

### Why not remove the taint?

The taint is the node's **reservation** for batch workloads. Removing it
"would solve" the Pending by allowing any Pod to be placed there, which
violates the operational objective and the task statement. The validator also checks
that the taint is still present.

### Taint, toleration, nodeSelector: who does what?

- `nodeSelector`/`nodeAffinity` **attract** a Pod to certain nodes.
- A taint **repels** Pods from a node.
- A toleration **allows** a Pod to ignore a given taint; it does not force
  placement on that node.

Here, the node is reserved by a taint; it is therefore enough to allow the Pod to
tolerate it. No `nodeName` is needed: forcing the node name bypasses the
scheduler and would hide the real mechanism.

## Verification

```bash
kubectl -n cka-t02 get pods -o wide
kubectl -n cka-t02 rollout status deployment/batch-worker
kubectl -n cka-t02 describe pod -l app=batch-worker | tail -n 20
bash validate.sh
```

Expected result:

- the Pod is `Running` with `NODE` in the `NODE` column;
- `1/1` ready replica;
- `describe node "$NODE"` still shows `dedicated=special:NoSchedule`;
- the scheduling events no longer mention an untolerated taint.

## Why this is realistic

- Reserving nodes for a class of workload (batch, GPU, database) via
  taints is a common practice; forgetting the toleration on the workload
  side produces exactly this `Pending`.
- The event message is the most reliable source of information: it
  immediately distinguishes an affinity constraint from an untolerated taint.
- Removing the taint is the dangerous reflex: it restores scheduling at the cost
  of the isolation guarantee. The exam checks that the candidate fixes the
  workload, not the infrastructure.
