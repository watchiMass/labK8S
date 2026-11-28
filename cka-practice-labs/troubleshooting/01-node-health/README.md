# Worker node recovery

**Level 1 · 7 minutes · 50 points · Environment: kubeadm-VMs**

One worker of the cluster is no longer healthy. The exercise records the name
of the affected worker in `node.txt` (created by `setup.sh`). Namespace
`cka-t01` contains a Pod named `probe` that is pinned to that worker and cannot
start while the node is unavailable.

## Task

Bring the worker back into service:

1. The node named in `node.txt` must report the `Ready` condition `True`.
2. The fix must persist across a reboot: the node must come back healthy
   without any manual action after the machine restarts.
3. Pod `probe` in namespace `cka-t01` must be `Running` and scheduled on that
   worker (its `.spec.nodeName` must equal the node name in `node.txt`).
4. Do not reset or rejoin the node.
5. Do not modify any other node or workload.

## Prerequisites

- The 3-node Vagrant lab: one kubeadm control-plane node and at least one
  worker.
- All commands are run from the control-plane node.
- Passwordless SSH and `sudo` from the control-plane node to the worker.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
