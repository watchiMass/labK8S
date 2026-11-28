#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-38-crds-setup
if [[ -e "$MARKER" || -e $HOME/resources.yaml || -e $HOME/subject.yaml ]]; then
  echo "Setup marker or exercise output file already exists; refusing to overwrite." >&2
  exit 1
fi
kubectl cluster-info >/dev/null
touch "$MARKER"

if kubectl get crd certificates.cert-manager.io >/dev/null 2>&1; then
  echo "cert-manager CRDs already exist; keeping the installed versions unchanged."
else
  kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.14.0/cert-manager.crds.yaml
fi
echo "CRD prerequisites ready. No cert-manager controller is needed for this schema exercise."
