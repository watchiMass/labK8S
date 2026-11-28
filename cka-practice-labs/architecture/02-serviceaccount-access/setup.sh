#!/usr/bin/env bash
# Prepares the scenario for the "Cluster-wide node access for a
# ServiceAccount" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a02
SA=node-inventory
CLUSTER_ROLE=node-lister
CLUSTER_ROLE_BINDING=node-inventory

# The exercise creates cluster-scoped objects: remove them first so that a
# re-run always starts from a clean, permission-less state.
info "Removing any previous RBAC objects for this exercise..."
kubectl delete clusterrolebinding "$CLUSTER_ROLE_BINDING" --ignore-not-found >/dev/null 2>&1 || true
kubectl delete clusterrole "$CLUSTER_ROLE" --ignore-not-found >/dev/null 2>&1 || true

info "Resetting namespace $NS..."
delete_namespaces "$NS"

kubectl create namespace "$NS" >/dev/null
kubectl -n "$NS" create serviceaccount "$SA" >/dev/null

kubectl -n "$NS" get serviceaccount "$SA" >/dev/null

info "Scenario ready. ServiceAccount $NS/$SA exists and has no permissions yet."
