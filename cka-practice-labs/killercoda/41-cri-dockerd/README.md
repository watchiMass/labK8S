# CRI-Dockerd

**Environment: kubeadm-VMs · ~20 minutes**

> **Destructive:** installs cri-dockerd and changes sysctls; reset restores the recorded state.

> Run this exercise on a disposable worker node (or the control plane if you accept the risk), after copying the directory.

## Lab Requirements

- Docker installed and running.
- The `br_netfilter` kernel module loaded so the bridge sysctl exists.

## Tasks

1. Install the Debian package `~/cri-dockerd.deb` with `dpkg`.
2. Enable and start the `cri-docker` service.
3. Set these kernel parameters:
   - `net.bridge.bridge-nf-call-iptables=1`
   - `net.ipv6.conf.all.forwarding=1`
   - `net.ipv4.ip_forward=1`
   - `net.netfilter.nf_conntrack_max=131072`

## Cleanup

```bash
bash reset.sh
```
