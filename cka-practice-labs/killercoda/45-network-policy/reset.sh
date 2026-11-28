#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-45-network-policy-setup
POLICY_DIR=$HOME/network-policies
if [[ ! -f "$MARKER" ]]; then
  echo "Setup marker missing; nothing is deleted to protect existing resources." >&2
  exit 1
fi

kubectl delete namespace frontend backend --ignore-not-found=true
rm -f "$POLICY_DIR/network-policy-1.yaml" "$POLICY_DIR/network-policy-2.yaml" "$POLICY_DIR/network-policy-3.yaml"
if [[ -d "$POLICY_DIR" ]] && [[ -z "$(find "$POLICY_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  rmdir "$POLICY_DIR"
fi
rm -f "$MARKER"
