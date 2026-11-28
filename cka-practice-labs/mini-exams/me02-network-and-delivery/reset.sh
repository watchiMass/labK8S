#!/usr/bin/env bash
# Restores the environment after the "Network and delivery" mini-exam.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS_ING=cka-me02-ingress
NS_NET=cka-me02-netpol
NS_GW=cka-me02-gw
NS_HELM=cka-me02-helm
NS_RBAC=cka-me02-rbac

if command -v helm >/dev/null 2>&1; then
  info "Uninstalling Helm release storefront (if present)..."
  helm -n "$NS_HELM" uninstall storefront >/dev/null 2>&1 || true
else
  warn "helm is not installed; the namespace deletion will drop the release."
fi

info "Deleting the five namespaces..."
kubectl delete namespace "$NS_ING" "$NS_NET" "$NS_GW" "$NS_HELM" "$NS_RBAC" \
  --ignore-not-found --wait=true --timeout=240s >/dev/null 2>&1 || true

info "Removing the generated chart and recorded endpoints..."
rm -rf "$SCRIPT_DIR/chart"
rm -f "$SCRIPT_DIR/nodeport.txt" "$SCRIPT_DIR/nodeip.txt"

info "Reset complete. ingress-nginx and the Gateway API CRDs stay installed."
