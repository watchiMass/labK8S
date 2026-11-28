#!/usr/bin/env bash
set -euo pipefail

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
sudo grep -Eq -- '--etcd-servers=.*:2379([,[:space:]]|$)' "$MANIFEST"
if sudo grep -Eq -- '--etcd-servers=.*:2380([,[:space:]]|$)' "$MANIFEST"; then
  echo "The manifest still points to the etcd peer port 2380." >&2
  exit 1
fi

kubectl get nodes >/dev/null
kubectl get pods -n kube-system -o wide | grep -Eq 'kube-apiserver-[^[:space:]]+[[:space:]]+1/1[[:space:]]+Running'
echo "Manifest fixed and API server operational."
