#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

BACKUP=${STATE_DIR}/cka-prep-41-state
if [[ -f "$BACKUP" ]]; then
  while IFS='=' read -r key value; do
    case "$key" in
      net.bridge.bridge-nf-call-iptables|net.ipv6.conf.all.forwarding|net.ipv4.ip_forward|net.netfilter.nf_conntrack_max) sudo sysctl -w "$key=$value" >/dev/null ;;
      service_active) [[ "$value" == true ]] && sudo systemctl start cri-docker || sudo systemctl stop cri-docker || true ;;
      service_enabled) [[ "$value" == true ]] && sudo systemctl enable cri-docker >/dev/null || sudo systemctl disable cri-docker >/dev/null || true ;;
      package_installed) [[ "$value" == false ]] && sudo dpkg -r cri-dockerd >/dev/null || true ;;
    esac
  done < "$BACKUP"
fi
rm -f "$HOME/cri-dockerd.deb" ${STATE_DIR}/cri-dockerd.deb "$BACKUP"
