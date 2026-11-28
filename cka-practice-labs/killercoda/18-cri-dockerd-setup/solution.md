# Solution — Install and configure cri-dockerd

## Root cause / approach

Since Kubernetes 1.24, dockershim has been removed. `cri-dockerd` is a CRI shim that exposes Docker as a container runtime on the `/run/cri-dockerd.sock` socket. It requires Docker running, the `overlay` and `br_netfilter` kernel modules, the network sysctls, and the `cri-docker.service` and `cri-docker.socket` systemd units.

## Steps

```bash
# 1. Kernel modules and sysctls
sudo modprobe overlay
sudo modprobe br_netfilter
printf 'overlay\nbr_netfilter\n' | sudo tee /etc/modules-load.d/k8s.conf

sudo tee /etc/sysctl.d/99-kubernetes-cri.conf >/dev/null <<'EOF'
net.bridge.bridge-nf-call-iptables = 1
net.ipv4.ip_forward = 1
EOF
sudo sysctl --system

# 2. Docker must run before cri-dockerd
sudo apt-get update
sudo apt-get install -y docker.io
sudo systemctl enable --now docker

# 3. cri-dockerd Debian package (adjust version/codename/architecture if needed)
wget -O /tmp/cri-dockerd.deb \
  https://github.com/Mirantis/cri-dockerd/releases/download/v0.3.20/cri-dockerd_0.3.20.3-0.debian-bullseye_amd64.deb
sudo dpkg -i /tmp/cri-dockerd.deb

# 4. The package ships cri-docker.service and cri-docker.socket
sudo systemctl daemon-reload
sudo systemctl enable --now cri-docker.socket cri-docker.service
ls -l /run/cri-dockerd.sock

sudo crictl --runtime-endpoint unix:///run/cri-dockerd.sock version
```

## Verification

```bash
bash validate.sh
```

Expected: `overlay` and `br_netfilter` loaded, both sysctls set to `1`, both units `active`, the socket present, and `crictl version` answering.

## Notes

- **Destructive node-level exercise**: do not run it on a shared cluster. `reset.sh` stops and disables cri-dockerd but does not uninstall the package or Docker.
- The validator does not check Docker explicitly, but `cri-dockerd` cannot serve as a runtime without it.
- `cri-docker.service` is provided by the Debian package; with the `.tgz` archive, copy the units from `packaging/systemd/` in the cri-dockerd repository.
