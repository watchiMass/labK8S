# Exercise 23 — Resource Requests Tuning

**Environment: kubeadm-VMs · ~12 minutes**

> Requires at least two schedulable nodes with limited resources.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- At least 2 nodes with limited resources.
- Run `bash setup.sh` to confirm the node count and available capacity.

## Tasks

1. Create a namespace called `exercise-23`.
2. Create a Deployment named `webapp` with:
   - 3 replicas
   - Image `nginx:1.27`
   - Requests: `512Mi` memory and `500m` CPU per replica. Raise them if all three Pods still schedule.
3. Observe the Pods that remain `Pending` and the scheduler event explaining why.
4. Check each node's allocatable and already-allocated resources.
5. Calculate requests that allow 3 replicas to fit, based on the actual node capacity.
6. Update the Deployment with the lower requests.
7. Verify all 3 Pods are Running.
8. Document the calculation.

## Cleanup

```bash
bash reset.sh
```
