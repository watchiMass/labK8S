#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

kubectl cluster-info >/dev/null
node_count="$(kubectl get nodes --no-headers | wc -l)"
if (( node_count < 2 )); then
  echo "This exercise requires a multi-node kubeadm cluster (control plane + worker)." >&2
  exit 1
fi

if ! command -v kubeadm >/dev/null 2>&1; then
  echo "Run setup.sh from a kubeadm control plane node." >&2
  exit 1
fi

kubectl get nodes -o wide
kubeadm version
echo "Prerequisites detected. The cluster must remain disposable."
