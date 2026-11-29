#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

# The API may still be down, so this validator must not call need_kubectl.
MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml

check "kube-apiserver --etcd-servers uses the etcd client port 2379" \
  sudo grep -Eq -- '--etcd-servers=.*:2379([,[:space:]]|$)' "$MANIFEST"

check "kube-apiserver --etcd-servers does not use the etcd peer port 2380" \
  bash -c '[[ -f "$1" ]] || exit 1; ! sudo grep -Eq -- "--etcd-servers=.*:2380([,[:space:]]|$)" "$1"' _ "$MANIFEST"

check "kubectl can list nodes" kubectl get nodes

check "kube-apiserver Pod is Running 1/1" \
  bash -c 'kubectl get pods -n kube-system -o wide | grep -Eq "kube-apiserver-[^[:space:]]+[[:space:]]+1/1[[:space:]]+Running"'

summary
