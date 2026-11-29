#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

# Node-level checks: this exercise runs on the target node, so no need_kubectl.

check "Kernel module overlay is loaded" bash -c "lsmod | grep -q '^overlay '"
check "Kernel module br_netfilter is loaded" bash -c "lsmod | grep -q '^br_netfilter '"

value=$(sysctl -n net.bridge.bridge-nf-call-iptables 2>/dev/null || true)
check_eq "net.bridge.bridge-nf-call-iptables is enabled" "$value" "1"

value=$(sysctl -n net.ipv4.ip_forward 2>/dev/null || true)
check_eq "net.ipv4.ip_forward is enabled" "$value" "1"

check "cri-docker.service is active" sudo systemctl is-active --quiet cri-docker.service
check "cri-docker.socket is active" sudo systemctl is-active --quiet cri-docker.socket
check "CRI socket exists at /run/cri-dockerd.sock" test -S /run/cri-dockerd.sock
check "crictl reports the cri-dockerd runtime" sudo crictl --runtime-endpoint unix:///run/cri-dockerd.sock version

summary
