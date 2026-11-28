#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Checking the exercise criteria"

[[ -S /run/cri-dockerd.sock ]]
sudo systemctl is-active --quiet cri-docker.service
lsmod | grep -q '^overlay '
lsmod | grep -q '^br_netfilter '
[[ "$(cat /proc/sys/net/ipv4/ip_forward)" == 1 ]]
grep -sR -F 'unix:///run/cri-dockerd.sock' /var/lib/kubelet /etc/systemd/system/kubelet.service.d
sudo crictl --runtime-endpoint unix:///run/cri-dockerd.sock version
kubectl get nodes -o json | python3 -c 'import json,sys; nodes=json.load(sys.stdin)["items"]; assert nodes and all(any(c["type"]=="Ready" and c["status"]=="True" for c in n["status"].get("conditions",[])) for n in nodes)'
