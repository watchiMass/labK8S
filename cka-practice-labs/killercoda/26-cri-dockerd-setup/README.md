# Exercise 26 — CRI-dockerd Installation and Configuration

**Environment: kubeadm-VMs · ~25 minutes**

> **Destructive:** installs and reconfigures cri-dockerd. Do not run on a shared cluster.

> Run this exercise on a disposable worker node (`ssh node01`), after copying the directory: `scp -r ~/cka-practice-labs/killercoda/26-cri-dockerd-setup node01:~/`.

## Lab Requirements

- A disposable worker node. Do not change the runtime on a shared or production node.

## Tasks

1. Ensure Docker Engine is installed and running.
2. Download and install the cri-dockerd `.deb` package from GitHub releases.
3. Enable IP forwarding and load the `overlay` and `br_netfilter` kernel modules.
4. Enable and start `cri-docker.socket` and `cri-docker.service`.
5. Verify the socket exists at `/run/cri-dockerd.sock`.
6. Configure kubelet to use `unix:///run/cri-dockerd.sock` as its container runtime endpoint.
7. Restart kubelet and verify the node is `Ready`.

## Cleanup

```bash
bash reset.sh
```
