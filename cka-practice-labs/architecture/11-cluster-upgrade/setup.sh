#!/usr/bin/env bash
# Prepares the scenario for the "Cluster upgrade" exercise.
# This script only inspects the cluster; it changes nothing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_kubectl
need_cmd kubeadm "kubeadm is required on the control-plane node."
need_cmd curl "curl is required to check the v1.37 package repository."

TARGET_VERSION="v1.37.0"
REPO_URL="https://pkgs.k8s.io/core:/stable:/v1.37/deb/Release"

versions="$(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.status.nodeInfo.kubeletVersion}{"\n"}{end}' 2>/dev/null \
  | sed '/^$/d' | sort -u)" || true
if [[ -z "$versions" ]]; then
  die "Could not read the kubelet versions from the cluster."
fi

bad_versions="$(printf '%s\n' "$versions" | grep -vE '^v1\.36\.' || true)"
if [[ -n "$bad_versions" ]]; then
  die "This exercise must start on Kubernetes v1.36.x. Found: $(printf '%s' "$versions" | tr '\n' ' '). Rebuild the Vagrant lab to return to v1.36."
fi

current_version="$(printf '%s\n' "$versions" | head -n1)"
printf '%s\n' "$current_version" > "$SCRIPT_DIR/before.txt"
info "Current cluster version recorded in before.txt: $current_version"

info "Checking that the v1.37 package repository is reachable..."
if ! curl -fsSL --max-time 30 -o /dev/null "$REPO_URL"; then
  die "The v1.37 package repository is not reachable: $REPO_URL. Check network access from the control-plane node."
fi

info "Scenario ready. Upgrade the control plane and both workers to $TARGET_VERSION."
info "before.txt holds the original version."
