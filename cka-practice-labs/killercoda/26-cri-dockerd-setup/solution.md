# Solution — Install cri-dockerd and switch kubelet to it

## Root cause / approach

Kubernetes 1.24+ no longer ships dockershim. `cri-dockerd` exposes Docker through the CRI socket `/run/cri-dockerd.sock`; kubelet must point its `--container-runtime-endpoint` at that socket. Docker must be running, the `overlay` and `br_netfilter` modules loaded, and `net.ipv4.ip_forward=1` set. **Destructive exercise**: changing the runtime recreates the node's Pods.

## Steps

```bash
sudo apt-get update
sudo apt-get install -y docker.io
sudo systemctl enable --now docker

wget -O /tmp/cri-dockerd.deb \
  https://github.com/Mirantis/cri-dockerd/releases/download/v0.3.20/cri-dockerd_0.3.20.3-0.debian-bullseye_amd64.deb
sudo dpkg -i /tmp/cri-dockerd.deb

sudo modprobe overlay
sudo modprobe br_netfilter
printf 'overlay\nbr_netfilter\n' | sudo tee /etc/modules-load.d/k8s.conf
printf 'net.ipv4.ip_forward = 1\n' | sudo tee /etc/sysctl.d/99-kubernetes-cri.conf
sudo sysctl --system

sudo systemctl daemon-reload
sudo systemctl enable --now cri-docker.socket cri-docker.service
ls -l /run/cri-dockerd.sock

# kubelet: point the runtime at cri-dockerd
sudo sed -i 's|--container-runtime-endpoint=[^ "]*|--container-runtime-endpoint=unix:///run/cri-dockerd.sock|' \
  /var/lib/kubelet/kubeadm-flags.env
sudo grep -q 'container-runtime-endpoint' /var/lib/kubelet/kubeadm-flags.env || \
  sudo sed -i 's|KUBELET_KUBEADM_ARGS="|KUBELET_KUBEADM_ARGS="--container-runtime-endpoint=unix:///run/cri-dockerd.sock |' \
    /var/lib/kubelet/kubeadm-flags.env

sudo systemctl daemon-reload
sudo systemctl restart kubelet
kubectl wait --for=condition=Ready node --all --timeout=180s
kubectl get nodes
```

## Verification

```bash
bash validate.sh
```

## Notes

- **Destructive and node-level**: run it on a disposable worker, not a shared control-plane. Changing the control-plane runtime recreates the static Pods (`etcd`, `kube-apiserver`, etc.).
- The validator requires the socket, an active `cri-docker.service`, the modules, `ip_forward=1`, `unix:///run/cri-dockerd.sock` present under `/var/lib/kubelet` or `kubelet.service.d`, `crictl version`, and all nodes `Ready`.
- If kubelet reads its configuration from `/var/lib/kubelet/config.yaml`, replace `containerRuntimeEndpoint` there with `unix:///run/cri-dockerd.sock`.
- `reset.sh` stops and disables cri-dockerd but keeps the package and the kubelet configuration.
