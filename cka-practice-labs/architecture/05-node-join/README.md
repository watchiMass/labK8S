# Rejoin a worker node

**Level 2 · 12 minutes · 85 points · Environment: kubeadm-VMs**

Namespace `cka-a05` contains a DaemonSet named `node-agent`. One worker was
taken out of service for maintenance: it was drained, its kubeadm state was
reset, its kubelet was stopped, and its Node object was deleted. The control
plane and the other worker are healthy.

The name of the worker to repair is stored in `node.txt` in this directory.

## Task

Return the recorded worker to the existing cluster using kubeadm.

Requirements:

1. The host named in `node.txt` must be registered again as a Kubernetes node
   with the same name.
2. Its kubelet service must be active on that host.
3. The node must report the `Ready` condition.
4. DaemonSet `node-agent` in namespace `cka-a05` must have a `Running` Pod
   scheduled on that node.
5. The rest of the cluster must remain intact: do not run `kubeadm init`, do
   not recreate the cluster, and do not reset the control-plane node or the
   other worker.
6. Do not modify the `node-agent` DaemonSet.

Only the Kubernetes documentation may be used.

## Prerequisites

- The 3-node Vagrant lab: one control-plane node and two workers.
- `kubectl` configured against the cluster.
- SSH access from the control-plane node to the workers, with passwordless
  `sudo` on the workers (`ssh <worker>` as the `candidate` user).
- Image `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
