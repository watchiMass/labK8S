#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

test -s $HOME/argo-helm.yaml
if grep -Eq '^kind: CustomResourceDefinition$' $HOME/argo-helm.yaml; then
  echo "CRDs are present in the Helm rendering" >&2
  exit 1
fi
grep -q 'name: argocd-server' $HOME/argo-helm.yaml
grep -q 'namespace: argocd' $HOME/argo-helm.yaml
echo "Argo CD Helm rendering present, without CRDs, with argocd-server in the argocd namespace."
