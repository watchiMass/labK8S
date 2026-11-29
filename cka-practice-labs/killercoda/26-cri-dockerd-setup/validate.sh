#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

# Node-level checks: this exercise runs on the target worker node.

check "CRI socket exists at /run/cri-dockerd.sock" test -S /run/cri-dockerd.sock
check "cri-docker.service is active" sudo systemctl is-active --quiet cri-docker.service
check "Kernel module overlay is loaded" bash -c "lsmod | grep -q '^overlay '"
check "Kernel module br_netfilter is loaded" bash -c "lsmod | grep -q '^br_netfilter '"

value=$(cat /proc/sys/net/ipv4/ip_forward 2>/dev/null || true)
check_eq "net.ipv4.ip_forward is enabled" "$value" "1"

check "kubelet uses unix:///run/cri-dockerd.sock as its runtime endpoint" \
  bash -c "grep -sR -F 'unix:///run/cri-dockerd.sock' /var/lib/kubelet /etc/systemd/system/kubelet.service.d"

check "crictl reports the cri-dockerd runtime" sudo crictl --runtime-endpoint unix:///run/cri-dockerd.sock version

node_count=$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')
ready_count=$(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' \
  2>/dev/null | grep -c '^True$' || true)
check "All nodes are Ready" \
  bash -c '[[ "${1:-0}" -gt 0 && "${1:-0}" -eq "${2:-0}" ]]' _ "$node_count" "$ready_count"

summary
