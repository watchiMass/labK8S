#!/usr/bin/env bash
# Restores the environment after the "Scoped RBAC for a developer" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a01

info "Deleting namespace $NS (the Role and RoleBinding go with it)..."
delete_namespaces "$NS"

# Be safe even if a candidate solved the task with cluster-scoped objects.
kubectl delete clusterrolebinding alice-pod-reader --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrole pod-reader --ignore-not-found >/dev/null 2>&1 || true

info "Reset complete."
