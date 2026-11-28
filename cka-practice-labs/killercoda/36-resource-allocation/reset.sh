#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

kubectl delete deployment wordpress-resources --ignore-not-found=true
rm -f ${STATE_DIR}/cka-prep-36-resource-allocation-setup
