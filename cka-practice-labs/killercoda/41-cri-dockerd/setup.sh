#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"
BACKUP=${STATE_DIR}/cka-prep-41-state
if [[ ! -f "$BACKUP" ]]; then
  {
    for key in net.bridge.bridge-nf-call-iptables net.ipv6.conf.all.forwarding net.ipv4.ip_forward net.netfilter.nf_conntrack_max; do
      printf '%s=%s\n' "$key" "$(sudo sysctl -n "$key" 2>/dev/null || echo 0)"
    done
    printf 'service_active=%s\n' "$(sudo systemctl is-active cri-docker >/dev/null 2>&1 && echo true || echo false)"
    printf 'service_enabled=%s\n' "$(sudo systemctl is-enabled cri-docker >/dev/null 2>&1 && echo true || echo false)"
    printf 'package_installed=%s\n' "$(dpkg-query -W -f='${Status}' cri-dockerd 2>/dev/null | grep -q 'install ok installed' && echo true || echo false)"
  } > "$BACKUP"
fi

# Download CRI Dockerd Debian package to the user's home, matching the question
DEB="$HOME/cri-dockerd.deb"
wget https://github.com/Mirantis/cri-dockerd/releases/download/v0.3.20/cri-dockerd_0.3.20.3-0.debian-bullseye_amd64.deb -O "$DEB"

echo "CRI Dockerd package downloaded to $DEB"
