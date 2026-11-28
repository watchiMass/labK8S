# Exercise 27 — CNI Installation (Calico/Tigera Operator)

**Environment: kubeadm-VMs · ~30 minutes**

> **Destructive:** requires a cluster with no CNI. setup.sh refuses when Cilium/Calico is present, so it is not runnable on the standard Cilium lab without rebuilding the cluster without a CNI.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- A disposable kubeadm cluster with at least two nodes and no existing CNI.
- `bash setup.sh` verifies the node count and stops if it detects a conflicting CNI.
- Do not install Calico on a shared or production cluster.
- The manifests are pinned to Calico v3.28.2. If your Kubernetes version is newer, use a supported Calico version.

## Tasks

1. Verify the Pod CIDR configured for kube-controller-manager.
2. Install the Tigera Operator:
   - Apply `https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/tigera-operator.yaml`.
   - Wait for the operator Deployment.
3. Create the Calico Installation by adapting the official `custom-resources.yaml`:
   - Source: `https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/custom-resources.yaml`
   - Set the Pod CIDR to match kube-controller-manager.
   - Configure the networking mode (VXLAN or BGP).
   - Apply it once; the Tigera operator expects a single Installation named `default`.
4. Wait for the `calico-system` Pods to be Ready.
5. Verify that nodes can ping each other and that Pods on different nodes can communicate.
6. Verify that a NetworkPolicy blocks disallowed traffic.

## Verify

```bash
k get deployment -n tigera-operator
k get pods -n calico-system
k get pods -n calico-system -l k8s-app=calico-node
bash validate.sh
```

## Cleanup

Do not remove Calico from a running cluster. Rebuild the disposable cluster to restore its previous CNI.
