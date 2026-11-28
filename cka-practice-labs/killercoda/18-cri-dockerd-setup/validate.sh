#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Checking the exercise criteria"

lsmod | grep -q '^overlay '
lsmod | grep -q '^br_netfilter '
[[ "$(sysctl -n net.bridge.bridge-nf-call-iptables)" == 1 ]]
[[ "$(sysctl -n net.ipv4.ip_forward)" == 1 ]]
sudo systemctl is-active --quiet cri-docker.service
sudo systemctl is-active --quiet cri-docker.socket
[[ -S /run/cri-dockerd.sock ]]
sudo crictl --runtime-endpoint unix:///run/cri-dockerd.sock version
