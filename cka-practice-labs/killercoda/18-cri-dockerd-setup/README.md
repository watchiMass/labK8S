# Exercise 18 — CRI-dockerd Installation and Configuration

**Environment: kubeadm-VMs · ~25 minutes**

> **Destructive:** installs and reconfigures cri-dockerd. Do not run on a shared cluster.

> Run this exercise on a disposable worker node (`ssh node01`), after copying the directory: `scp -r ~/cka-practice-labs/killercoda/18-cri-dockerd-setup node01:~/`.

## Lab Requirements

- Root or sudo access on a disposable Kubernetes node.

## Tasks

1. Load the kernel modules `overlay` and `br_netfilter`.
2. Set the kernel parameters `net.bridge.bridge-nf-call-iptables=1` and `net.ipv4.ip_forward=1` with sysctl.
3. Install Docker; it must be running before cri-dockerd starts.
4. Download and install the cri-dockerd binary from GitHub releases.
5. Create the systemd units `cri-docker.service` and `cri-docker.socket`.
6. Enable and start `cri-docker.service` and `cri-docker.socket`.
7. Verify the CRI socket is listening at `/run/cri-dockerd.sock`.

## Cleanup

```bash
bash reset.sh
```
