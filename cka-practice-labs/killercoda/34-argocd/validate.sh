#!/usr/bin/env bash
# Validates the "Argo CD Helm Template" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

FILE="$HOME/argo-helm.yaml"

check "~/argo-helm.yaml exists and is not empty" test -s "$FILE"

check "~/argo-helm.yaml does not contain a CustomResourceDefinition" \
  bash -c '[[ -s "$1" ]] && ! grep -Eq "^kind: CustomResourceDefinition$" "$1"' _ "$FILE"

manifest=$(cat "$FILE" 2>/dev/null || true)
check_contains "~/argo-helm.yaml defines argocd-server" "$manifest" "name: argocd-server"
check_contains "~/argo-helm.yaml uses the argocd namespace" "$manifest" "namespace: argocd"

summary
