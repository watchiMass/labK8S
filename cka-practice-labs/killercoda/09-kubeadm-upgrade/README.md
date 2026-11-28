# Exercise 09 — kubeadm Cluster Upgrade

**Environment: kubeadm-VMs · ~30 minutes**

> **Destructive and irreversible:** upgrades kubeadm/kubelet. Rebuild the lab afterwards to return to v1.36.7.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- A disposable multi-node kubeadm cluster with at least one control-plane node and one worker.
- Matching OS package repositories for the current and target Kubernetes versions.
- SSH and sudo on every node; cluster-admin access from the control plane.
- Do not run this exercise on kind, Minikube's default single-node profile, or a shared cluster.

## Tasks

1. Check the current cluster version (`k get nodes`, `kubeadm version`).
2. Upgrade the control-plane node:
   a. Update the kubeadm package to the target version.
   b. Run `kubeadm upgrade plan`.
   c. Run `kubeadm upgrade apply` with the target version shown by the plan.
   d. Upgrade the kubelet and kubectl packages.
   e. Restart kubelet.
3. Upgrade a worker node:
   a. Drain the worker node.
   b. Update the kubeadm, kubelet, and kubectl packages on the worker.
   c. Run `kubeadm upgrade node`.
   d. Restart kubelet.
   e. Uncordon the worker.
4. Verify all nodes show the new version.

## Verify

```bash
k get nodes
kubeadm version
kubelet --version
kubectl version --client
```

## Cleanup

No cleanup is needed — this is a one-way upgrade.
