# Rebuild the cluster from scratch

**Level 3 · 25 minutes · 120 points · Environment: kubeadm-VMs**

> **Warning:** this exercise destroys the Kubernetes cluster. The API is down
> until you rebuild it. Run it last, or rebuild the Vagrant lab afterwards.

`setup.sh` has reset every node of the lab: it ran `kubeadm reset -f`, removed
`/etc/cni/net.d` and stopped the kubelet, on the control plane and on both
workers. `/etc/apt` and containerd were left untouched, but the control plane,
the CNI configuration and the Kubernetes objects are gone. `kubectl` cannot
reach any API server.

Two files were prepared for you in this directory:

- `kubeadm-config.yaml` — the `kubeadm` configuration to use for the control
  plane (Kubernetes v1.36.7, `controlPlaneEndpoint` and `advertiseAddress`
  192.168.56.10, pod subnet `10.244.0.0/16`, containerd CRI socket);
- `workers.txt` — the names of the two worker nodes, one per line.

## Task

Rebuild a working 3-node cluster with `kubeadm` and Cilium.

1. Initialize the control plane with `kubeadm` using `kubeadm-config.yaml`.
2. Copy the new `/etc/kubernetes/admin.conf` to `$HOME/.kube/config` so that
   `kubectl` works.
3. Install the Cilium CNI with `cilium install --set ipam.mode=kubernetes`.
   Make sure the Cilium DaemonSets can be scheduled on nodes that are still
   `NotReady` during the CNI bootstrap.
4. Join both workers listed in `workers.txt` with a fresh join command
   (`kubeadm token create --print-join-command`).
5. Verify that the cluster has exactly 3 `Ready` nodes, and that CoreDNS,
   Cilium and `kube-proxy` are Ready.
6. Create namespace `cka-a12` and a Deployment named `smoke` (1 replica,
   image `busybox:1.36`, command `sleep 3600`).
7. From the `smoke` Pod, DNS resolution of
   `kubernetes.default.svc.cluster.local` must succeed.

Constraints:

- Use the provided `kubeadm-config.yaml`; do not change the pod subnet.
- Do not reinstall the operating system or containerd.
- Do not install another CNI.

## Prerequisites

- The 3-node Vagrant lab, run from the kubeadm control-plane node.
- Passwordless SSH and `sudo` from the control-plane node to the workers.
- The Cilium CLI (`cilium`) installed on the control-plane node.
- Network access to pull the control-plane and Cilium images if they are not
  cached.

## Workflow

```bash
bash setup.sh      # destroy the cluster and prepare the rebuild
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # restore a working 3-node cluster (even if unsolved)
```

`reset.sh` is idempotent: if the cluster is already healthy it only deletes the
`cka-a12` namespace; otherwise it rebuilds the control plane, installs Cilium
and rejoins the workers.
