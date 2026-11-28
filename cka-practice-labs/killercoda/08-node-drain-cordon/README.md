# Exercise 08 — Node Drain and Cordon

**Environment: kubeadm-VMs · ~12 minutes**

> Cordons/drains a worker; reset uncordons it and deletes the test Deployment.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- A cluster with at least one control-plane node and one worker node.
- `bash setup.sh` selects a worker (or accepts `NODE_NAME=<node>`) and saves its cordon state.

## Tasks

1. List all nodes and identify the worker selected by `setup.sh`.
2. Cordon the worker node.
3. Verify the node shows `SchedulingDisabled`.
4. In the `default` namespace, create a Deployment named `drain-test` with 3 replicas and observe where the Pods are scheduled.
5. Drain the worker node, handling DaemonSets and local data.
6. Verify all non-DaemonSet Pods have been evicted from the node.
7. Uncordon the node.
8. Scale `drain-test` to 6 replicas and verify Pods can be scheduled on the uncordoned node.

## Cleanup

```bash
bash reset.sh
```
