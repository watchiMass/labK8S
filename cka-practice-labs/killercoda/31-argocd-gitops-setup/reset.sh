#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-31-argocd-gitops-setup
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker absent; nothing is deleted to protect existing resources." >&2
  exit 1
fi

if [[ -f application.yaml ]]; then
  kubectl delete -f application.yaml --ignore-not-found=true
fi
kubectl delete namespace argocd-demo --ignore-not-found=true
kubectl delete namespace argocd --ignore-not-found=true
rm -f application.yaml "$MARKER"
echo "Argo CD CRDs are kept because they are cluster-scoped."
