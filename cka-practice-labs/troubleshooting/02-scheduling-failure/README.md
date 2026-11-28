# Batch workload placement

**Level 1 · 6 minutes · 50 points · Environment: both**

The node named in `node.txt` is reserved for batch workloads. Namespace
`cka-t02` contains Deployment `batch-worker` (1 replica), whose Pod stays
`Pending` instead of running on that node.

## Task

Make Deployment `batch-worker` run on the reserved node:

1. The Pod of `batch-worker` must be `Running` and scheduled on the node named
   in `node.txt` (its `.spec.nodeName` must equal that node name).
2. Deployment `batch-worker` must report 1 ready replica.
3. The reservation on the node must remain in place: do not modify or remove
   it.
4. Do not modify the node, and do not use `nodeName` in the Pod spec.

## Prerequisites

- A Kubernetes cluster with at least one schedulable node (the Vagrant lab or
  a single-node kubeadm environment).
- Image `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
