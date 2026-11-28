# Solution — Install Calico with the Tigera operator

## Root cause / approach

A kubeadm cluster without a CNI has `NotReady` nodes and Pods without IPs. The Tigera operator installs and manages Calico (the `calico-node` DaemonSet, IPAM, NetworkPolicy enforcement). The Pod CIDR must match kube-controller-manager's, and there must be **no** pre-existing CNI. `setup.sh` therefore refuses the standard Cilium lab: this exercise requires a disposable cluster rebuilt without a CNI.

## Steps

```bash
# Prerequisite: 2-node kubeadm cluster without a CNI
bash setup.sh   # checks >= 2 nodes and the absence of Calico/Cilium/Flannel/Weave

# 1. Pod CIDR configured for the control-plane
sudo grep -n -- '--cluster-cidr' /etc/kubernetes/manifests/kube-controller-manager.yaml
# kubeadm default: 10.244.0.0/16

# 2. Tigera operator (create, do not apply)
kubectl create -f https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/tigera-operator.yaml
kubectl rollout status deployment/tigera-operator -n tigera-operator --timeout=180s

# 3. Calico installation: match the cluster CIDR
curl -fsSLO https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/custom-resources.yaml
sed -i 's#cidr: 192.168.0.0/16#cidr: 10.244.0.0/16#' custom-resources.yaml
kubectl create -f custom-resources.yaml

# 4. Wait for the Calico agents
kubectl wait --for=condition=Ready pod -n calico-system -l k8s-app=calico-node --timeout=300s
kubectl get pods -n calico-system
kubectl get nodes
```

## Verification

```bash
bash validate.sh
```

The validator checks the `tigera-operator` rollout, ready `calico-node` Pods, at least two nodes, HTTP communication between Pods on different nodes, and a flow blocked by a NetworkPolicy.

## Notes

- **Not runnable on the Cilium lab**: `setup.sh` detects `cilium`/`calico-node` and stops. Rebuild a kubeadm cluster without a CNI (`kubeadm init --pod-network-cidr=10.244.0.0/16`, then `kubeadm join`, without installing any CNI), or use an equivalent disposable cluster.
- `custom-resources.yaml` creates a single `Installation` named `default`; do not apply it twice.
- The default network mode is VXLAN (`VXLANCrossSubnet`). For BGP, edit `calicoNetwork` before applying.
- Calico is cluster-wide: `reset.sh` does not remove it; destroy and recreate the cluster.
- The manifests are pinned to v3.28.2; use a Calico version supported by your Kubernetes version.
