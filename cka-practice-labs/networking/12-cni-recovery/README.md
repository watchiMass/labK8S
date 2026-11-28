# CNI recovery

**Level 3 · 15 minutes · 120 points · Environment: kubeadm-VMs**

The cluster is a 3-node kubeadm lab. Namespace `cka-n12` contains a Deployment
`probe` (2 replicas, `busybox`, spread across nodes). The cluster has lost its
CNI: new Pods stay `Pending`/`ContainerCreating`, so the `probe` Pods never
become Ready. The control plane, the API server and the existing workloads are
still running.

The Cilium CLI is installed at `/usr/local/bin/cilium`.

## Task

Restore the cluster CNI using Cilium.

1. Restore the Cilium installation. The Cilium release/operator still exists
   (only its agents and configuration were removed), so use `cilium upgrade`;
   fall back to `cilium install` only if the release is gone:

   ```bash
   cilium upgrade --set ipam.mode=kubernetes
   ```

2. Make sure the Cilium agents run on **every** node. If they stay
   unscheduled on a node (for example because it is `NotReady` or carries a
   taint), add a broad toleration that accepts every taint.
3. Restore pod-to-pod and cluster DNS connectivity across the three nodes.
4. Deployment `probe` must become Ready with 2/2 replicas, and its Pods must be
   able to resolve `kubernetes.default.svc.cluster.local`.

Constraints:

- Do not delete, reset or rebuild the nodes or the cluster.
- Do not remove the CNI binary or the CNI configuration files.
- Do not modify the `probe` Deployment, its Pods or namespace `cka-n12`.
- Do not replace Cilium with another CNI plugin.

Only the Kubernetes and Cilium documentation may be used.

## Prerequisites

- The 3-node Vagrant kubeadm lab (control plane + 2 workers).
- `kubectl` configured on the control plane.
- Cilium CLI installed (`/usr/local/bin/cilium`).
- Images `busybox:1.36` and the Cilium agent images must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
