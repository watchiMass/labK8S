#!/usr/bin/env bash
# Validates the "etcd Endpoint Fix" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml

check "kube-apiserver --etcd-servers points to an etcd client endpoint on port 2379" \
  bash -c 'sudo grep -Eq -- "$1" "$2"' \
  _ '--etcd-servers=https?://[^[:space:]]*:2379([,[:space:]]|$)' "$MANIFEST"

check "kube-apiserver manifest no longer references etcd peer port 2380" \
  bash -c '[[ -f "$1" ]] && sudo grep -q -- "--etcd-servers" "$1" && ! sudo grep -q ":2380" "$1"' \
  _ "$MANIFEST"

check "kube-apiserver container is running" \
  bash -c 'sudo crictl ps 2>/dev/null | grep -q kube-apiserver'

summary
