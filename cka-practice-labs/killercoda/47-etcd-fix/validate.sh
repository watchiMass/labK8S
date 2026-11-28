#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

sudo grep -Eq -- '--etcd-servers=https?://[^[:space:]]*:2379([,[:space:]]|$)' /etc/kubernetes/manifests/kube-apiserver.yaml
if sudo grep -q ':2380' /etc/kubernetes/manifests/kube-apiserver.yaml; then echo "Peer port 2380 is still present in the manifest" >&2; exit 1; fi
sudo crictl ps | grep -q kube-apiserver
