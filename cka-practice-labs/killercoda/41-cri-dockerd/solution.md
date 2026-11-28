# Solution — Install cri-dockerd and set the sysctls

## Root cause / approach

The `~/cri-dockerd.deb` package provides the CRI shim that lets a kubelet
using CRI drive the Docker daemon. Install it, enable the `cri-docker`
service, and apply the four required kernel parameters (bridge, IPv6/IPv4
forwarding, and conntrack). `br_netfilter` must be loaded for the
`bridge-nf-call-iptables` setting to exist.

## Steps

```bash
# Run on the control-plane node (base)

# 1. Load the required module and install the package
sudo modprobe br_netfilter
sudo dpkg -i ~/cri-dockerd.deb
sudo systemctl daemon-reload

# 2. Enable and start the service
sudo systemctl enable --now cri-docker

# 3. Apply the four kernel parameters
sudo sysctl -w net.bridge.bridge-nf-call-iptables=1
sudo sysctl -w net.ipv6.conf.all.forwarding=1
sudo sysctl -w net.ipv4.ip_forward=1
sudo sysctl -w net.netfilter.nf_conntrack_max=131072
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator checks package installation, the service `active` **and**
  `enabled` state, then the four current sysctl values.
- If `dpkg -i` reports missing dependencies, finish with
  `sudo apt-get install -f -y`.
- These settings are not persistent across reboots (`sysctl -w`). To make them
  durable, write them to `/etc/sysctl.d/99-cka.conf` and run
  `sudo sysctl --system`.
- **Destructive**: `setup.sh` records the initial state (sysctls, service,
  package) and `reset.sh` restores it, including uninstalling `cri-dockerd` if
  it was absent.
