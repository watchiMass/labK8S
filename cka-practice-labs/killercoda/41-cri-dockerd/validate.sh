#!/usr/bin/env bash
set -euo pipefail

dpkg-query -W -f='${Status}' cri-dockerd 2>/dev/null | grep -q 'install ok installed'
sudo systemctl is-active --quiet cri-docker
sudo systemctl is-enabled --quiet cri-docker
sudo sysctl -n net.bridge.bridge-nf-call-iptables | grep -Fx 1
sudo sysctl -n net.ipv6.conf.all.forwarding | grep -Fx 1
sudo sysctl -n net.ipv4.ip_forward | grep -Fx 1
sudo sysctl -n net.netfilter.nf_conntrack_max | grep -Fx 131072
echo "Package installed, cri-docker running and enabled, and all four sysctl parameters are correct."
