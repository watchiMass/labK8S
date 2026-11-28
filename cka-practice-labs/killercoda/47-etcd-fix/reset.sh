#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

k() { kubectl "$@"; }

if [[ -f ${STATE_DIR}/kube-apiserver.yaml.bak ]]; then
  sudo cp ${STATE_DIR}/kube-apiserver.yaml.bak /etc/kubernetes/manifests/kube-apiserver.yaml
  sudo rm -f ${STATE_DIR}/kube-apiserver.yaml.bak
  echo "kube-apiserver manifest restored; wait for it to restart before using kubectl again."
else
  echo "Backup not found: manual restoration required." >&2
  exit 1
fi
