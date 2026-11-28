# Cluster upgrade

**Level 3 · 18 minutes · 120 points · Environment: kubeadm-VMs**

The cluster currently runs Kubernetes v1.36.x. The version found by `setup.sh`
is recorded in `before.txt`. The control plane and the two workers are healthy.

## Task

Upgrade the whole cluster to **v1.37.0** with `kubeadm` and the official v1.37
package repository.

Requirements:

1. The control plane must be upgraded first.
2. Every node (control plane and both workers) must report
   `status.nodeInfo.kubeletVersion` equal to `v1.37.0`.
3. The `kubeadm` binary on the control-plane node must also be `v1.37.0`
   (`kubeadm version -o short`).
4. All nodes must be `Ready` at the end. CoreDNS, Cilium and `kube-proxy` must
   be Ready.
5. Drain a worker before upgrading its kubelet, and uncordon it afterwards.
6. Do not upgrade the operating system. Do not upgrade or reinstall the CNI.

> **Note:** `reset.sh` does **not** downgrade the cluster. After this exercise
> the lab stays on v1.37.0. The Vagrant lab is disposable: rebuild it to return
> to v1.36.x.

## Prerequisites

- The 3-node Vagrant lab on Kubernetes v1.36.x: one kubeadm control-plane node
  and two workers.
- All commands are run from the control-plane node.
- Passwordless SSH and `sudo` from the control-plane node to the workers.
- Network access to `https://pkgs.k8s.io` for the v1.37 packages.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved; it does not downgrade)
```
