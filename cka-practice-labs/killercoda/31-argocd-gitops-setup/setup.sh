#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

kubectl cluster-info >/dev/null
MARKER=${STATE_DIR}/cka-31-argocd-gitops-setup
if kubectl get namespace argocd >/dev/null 2>&1; then
  echo "Argo CD appears to be installed already; use a disposable cluster or clean it up before this lab." >&2
  exit 1
fi
if kubectl get namespace argocd-demo >/dev/null 2>&1; then
  echo "Namespace argocd-demo already exists; this lab's cleanup will delete it." >&2
  exit 1
fi
if [[ -e "$MARKER" || -e application.yaml ]]; then
  echo "Setup marker or application.yaml already exists; move or clean it before starting." >&2
  exit 1
fi
touch "$MARKER"

echo "Prerequisites OK. This lab requires Internet access from the cluster to clone the Git repository."
