#!/usr/bin/env bash
# Validates the "CRI-Dockerd" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

check "cri-dockerd Debian package is installed" \
  bash -c 'dpkg-query -W -f="$1" cri-dockerd 2>/dev/null | grep -q "install ok installed"' \
  _ '${Status}'

check "cri-docker service is active" \
  bash -c 'sudo systemctl is-active --quiet cri-docker'

check "cri-docker service is enabled" \
  bash -c 'sudo systemctl is-enabled --quiet cri-docker'

check_eq "net.bridge.bridge-nf-call-iptables is 1" \
  "$(sudo sysctl -n net.bridge.bridge-nf-call-iptables 2>/dev/null || true)" "1"

check_eq "net.ipv6.conf.all.forwarding is 1" \
  "$(sudo sysctl -n net.ipv6.conf.all.forwarding 2>/dev/null || true)" "1"

check_eq "net.ipv4.ip_forward is 1" \
  "$(sudo sysctl -n net.ipv4.ip_forward 2>/dev/null || true)" "1"

check_eq "net.netfilter.nf_conntrack_max is 131072" \
  "$(sudo sysctl -n net.netfilter.nf_conntrack_max 2>/dev/null || true)" "131072"

summary
