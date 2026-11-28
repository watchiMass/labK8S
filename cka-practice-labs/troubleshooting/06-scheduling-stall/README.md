# Scheduling stall

**Level 2 · 10 minutes · 85 points · Environment: both**

This exercise runs on the kubeadm control-plane node, with passwordless `sudo`
available. The Kubernetes API answers normally and the control plane looks
healthy, but newly created Pods stay in `Pending`. Namespace `cka-t06` already
contains Deployment `pending-app` (1 replica, `busybox:1.36`), whose Pod has
never been scheduled.

## Task

Restore normal Pod scheduling and complete the rollout.

Requirements:

1. Every static Pod in namespace `kube-system` must be Running and Ready.
2. Deployment `pending-app` in namespace `cka-t06` must have its 1 replica Ready,
   and its Pod must be Running.
3. Do not delete, drain or reset the node, and do not run `kubeadm reset` or
   `kubeadm join`.
4. Do not restart the whole control plane (apiserver, etcd and
   controller-manager) to work around the problem.
5. Workloads in other namespaces must keep running.

Only the Kubernetes documentation may be used.

## Prerequisites

- A kubeadm control-plane node with `/etc/kubernetes/manifests`.
- Passwordless `sudo` for the current user.
- Image `busybox:1.36` must be pullable.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
