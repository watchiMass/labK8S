#!/usr/bin/env bash
# Restores the environment after the "Cluster-wide node access for a
# ServiceAccount" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a02
CLUSTER_ROLE=node-lister
CLUSTER_ROLE_BINDING=node-inventory

info "Deleting namespace $NS..."
delete_namespaces "$NS"

info "Deleting the cluster-scoped RBAC objects if they remain..."
kubectl delete clusterrolebinding "$CLUSTER_ROLE_BINDING" --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrole "$CLUSTER_ROLE" --ignore-not-found >/dev/null 2>&1 || true

info "Reset complete."
