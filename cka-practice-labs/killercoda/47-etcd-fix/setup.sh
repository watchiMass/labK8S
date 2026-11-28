#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP=${STATE_DIR}/kube-apiserver.yaml.bak
if sudo test -e "$BACKUP"; then
  echo "Backup already present; run reset.sh before starting over." >&2
  exit 1
fi
if ! sudo grep -Eq -- '--etcd-servers=.*:2379([,[:space:]]|$)' "$MANIFEST"; then
  echo "Manifest missing or etcd client port 2379 not found; setup interrupted." >&2
  exit 1
fi
kubectl get nodes >/dev/null

# Step 1: Backup current kube-apiserver manifest
sudo cp "$MANIFEST" "$BACKUP"

# Step 2: Simulate migration issue — change etcd client port to peer port 2380
sudo sed -i 's/:2379/:2380/g' "$MANIFEST"

# Step 3: Show kube-apiserver pod status/logs
echo "Checking kube-apiserver container..."
KAPISERVER_ID=$(sudo crictl ps -a | grep kube-apiserver | awk '{print $1}' | head -n 1)
if [ -n "$KAPISERVER_ID" ]; then
    sudo crictl logs "$KAPISERVER_ID" | tail -n 10 || true
else
    echo "kube-apiserver pod not found yet"
fi

# Step 4: Verify that kubectl fails as API server is down
kubectl get nodes || echo "As expected, API server is down due to misconfigured etcd client port."
