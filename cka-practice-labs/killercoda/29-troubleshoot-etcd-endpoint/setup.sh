#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP=${STATE_DIR}/cka-exercise-29-kube-apiserver.yaml.bak

kubectl get nodes >/dev/null
sudo test -f "$MANIFEST"
if sudo test -e "$BACKUP"; then
  echo "Backup already present: run reset.sh or check the node before continuing." >&2
  exit 1
fi
if ! sudo grep -Eq -- '--etcd-servers=.*:2379([,[:space:]]|$)' "$MANIFEST"; then
  echo "The manifest does not use the etcd client port 2379; unexpected initial state." >&2
  exit 1
fi

sudo cp "$MANIFEST" "$BACKUP"
sudo sed -i 's/:2379/:2380/g' "$MANIFEST"
echo "The kube-apiserver manifest is intentionally configured on the etcd peer port 2380."
