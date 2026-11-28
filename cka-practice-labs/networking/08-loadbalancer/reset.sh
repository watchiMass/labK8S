#!/usr/bin/env bash
# Restores the environment after the "Load balancer" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-n08

info "Deleting namespace $NS..."
delete_namespaces "$NS"

info "Deleting MetalLB IPAddressPool lab-pool and L2Advertisement lab-l2..."
kubectl -n metallb-system delete ipaddresspool lab-pool --ignore-not-found >/dev/null 2>&1 || true
kubectl -n metallb-system delete l2advertisement lab-l2 --ignore-not-found >/dev/null 2>&1 || true

info "Reset complete (MetalLB stays installed)."
