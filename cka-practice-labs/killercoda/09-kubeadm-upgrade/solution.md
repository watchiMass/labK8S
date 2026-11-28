# Solution — kubeadm Cluster Upgrade

## Root cause / approach

`kubeadm upgrade` upgrades the control plane and then each node, package by package. The target version depends on the configured repositories and must match everywhere (kubelet). The operation is irreversible.

## Steps

On the control-plane (`base`). Set the target version, the one proposed by `kubeadm upgrade plan`:
```bash
TARGET=1.37.0
TARGET_DEB=${TARGET}-1.1

sudo apt-mark unhold kubeadm kubelet kubectl
sudo apt-get update
sudo apt-get install -y kubeadm="${TARGET_DEB}"
sudo apt-mark hold kubeadm

sudo kubeadm upgrade plan
sudo kubeadm upgrade apply "v${TARGET}"

sudo apt-get install -y kubelet="${TARGET_DEB}" kubectl="${TARGET_DEB}"
sudo apt-mark hold kubelet kubectl
sudo systemctl daemon-reload
sudo systemctl restart kubelet
```

Then drain the worker from the control-plane and upgrade it:
```bash
NODE=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}')
kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data

ssh "$NODE"
TARGET=1.37.0; TARGET_DEB=${TARGET}-1.1
sudo apt-mark unhold kubeadm kubelet kubectl
sudo apt-get update
sudo apt-get install -y kubeadm="${TARGET_DEB}" kubelet="${TARGET_DEB}" kubectl="${TARGET_DEB}"
sudo kubeadm upgrade node
sudo systemctl daemon-reload
sudo systemctl restart kubelet
exit

kubectl uncordon "$NODE"
```

## Verification

```bash
kubectl get nodes
kubeadm version
kubelet --version
kubectl version --client
bash validate.sh
```

## Notes

- Irreversible: `reset.sh` does not downgrade anything; rebuild the lab to return to the original version (v1.36.7).
- Adapt `TARGET` to the version available in the repository; the Debian suffix (`-1.1`) varies by distribution.
- On a worker, use `kubeadm upgrade node` (not `plan`/`apply`), then restart kubelet and uncordon the node.
- Repeat the worker sequence (drain, packages, `kubeadm upgrade node`, kubelet, uncordon) for each worker: `validate.sh` requires an identical `kubeletVersion` on all nodes.
