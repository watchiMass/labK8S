#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-34-argocd-setup
OUTPUT=$HOME/argo-helm.yaml
kubectl cluster-info >/dev/null
command -v helm >/dev/null
if ! kubectl get crd applications.argoproj.io >/dev/null 2>&1; then
  echo "Installing Argo CD CRDs (the lab assumes they are pre-installed)..."
  for crd in application-crd appproject-crd applicationset-crd; do
    kubectl apply -f "https://raw.githubusercontent.com/argoproj/argo-cd/v2.13.0/manifests/crds/${crd}.yaml" >/dev/null \
      || { echo "Unable to install ${crd}.yaml (Internet access required)." >&2; exit 1; }
  done
fi
if kubectl get namespace argocd >/dev/null 2>&1 || [[ -e "$MARKER" || -e "$OUTPUT" ]]; then
  echo "Namespace argocd, setup marker, or output file already exists; refusing to overwrite." >&2
  exit 1
fi
touch "$MARKER"
echo "Prerequisites OK: Helm, Argo CD CRDs, and unused namespace/output path."
