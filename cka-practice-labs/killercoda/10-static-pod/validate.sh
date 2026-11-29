#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

MANIFEST_DIR="$(sudo grep -E '^staticPodPath:' /var/lib/kubelet/config.yaml 2>/dev/null | awk '{print $2}' | tr -d '"' || true)"
MANIFEST_DIR="${MANIFEST_DIR:-/etc/kubernetes/manifests}"

check "Manifest static-web.yaml exists in $MANIFEST_DIR" sudo test -f "$MANIFEST_DIR/static-web.yaml"

running=$(kubectl get pods -A -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.phase}{"\n"}{end}' 2>/dev/null | awk '$1 ~ /^static-web-/ && $2 == "Running"' | wc -l | tr -d ' ')
check "Static pod static-web-* is Running" test "$running" -gt 0

summary
