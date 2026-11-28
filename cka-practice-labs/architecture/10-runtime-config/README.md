# Worker runtime recovery

**Level 3 · 15 minutes · 120 points · Environment: kubeadm-VMs**

A worker node of the cluster is no longer healthy after an attempted container
runtime upgrade. The affected worker is recorded in `node.txt` (created by
`setup.sh`). Namespace `cka-a10` contains a Pod named `probe`, pinned to that
worker, which cannot start while the node is unavailable.

## Task

Bring the worker back into service without rebuilding the cluster.

Requirements:

1. The node named in `node.txt` must report the `Ready` condition `True`.
2. On that node, the `containerd` and `kubelet` services must both be `active`.
3. Pod `probe` in namespace `cka-a10` must be `Running` and scheduled on the
   worker named in `node.txt`.
4. The node must keep the same name; do not reset it, delete it, or rejoin it.
5. Do not modify any other node or workload.

## Prerequisites

- The 3-node Vagrant lab: one kubeadm control-plane node and two workers.
- All commands are run from the control-plane node.
- Passwordless SSH and `sudo` from the control-plane node to the workers.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
