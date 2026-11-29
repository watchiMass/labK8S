#!/usr/bin/env bash
# Validates the "Cluster-wide node access for a ServiceAccount" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a02
SA=node-inventory
SA_USER="system:serviceaccount:$NS:$SA"
CLUSTER_ROLE=node-lister
CLUSTER_ROLE_BINDING=node-inventory

info "Checking the effective permissions of $SA_USER..."

can_list=$(kubectl auth can-i list nodes --as="$SA_USER" 2>/dev/null || true)
check_eq "node-inventory can list Nodes cluster-wide" "$can_list" "yes"

can_get=$(kubectl auth can-i get nodes --as="$SA_USER" 2>/dev/null || true)
check_eq "node-inventory can get Nodes cluster-wide" "$can_get" "yes"

can_watch=$(kubectl auth can-i watch nodes --as="$SA_USER" 2>/dev/null || true)
check_eq "node-inventory can watch Nodes cluster-wide" "$can_watch" "yes"

grants_ok=0
if [[ "$can_list" == "yes" && "$can_get" == "yes" && "$can_watch" == "yes" ]]; then
  grants_ok=1
fi

if [[ "$grants_ok" -eq 1 ]]; then
  can_secrets=$(kubectl auth can-i get secrets --as="$SA_USER" -n "$NS" 2>/dev/null || true)
  check_eq "node-inventory cannot get Secrets in $NS" "$can_secrets" "no"
else
  fail "node-inventory cannot get Secrets in $NS" "node-inventory has the intended node access (ClusterRole and ClusterRoleBinding exist) so the denial is meaningful" "prerequisite missing"
fi

if [[ "$grants_ok" -eq 1 ]]; then
  can_pods=$(kubectl auth can-i list pods --as="$SA_USER" -n "$NS" 2>/dev/null || true)
  check_eq "node-inventory cannot list Pods in $NS" "$can_pods" "no"
else
  fail "node-inventory cannot list Pods in $NS" "node-inventory has the intended node access (ClusterRole and ClusterRoleBinding exist) so the denial is meaningful" "prerequisite missing"
fi

if [[ "$grants_ok" -eq 1 ]]; then
  can_delete=$(kubectl auth can-i delete nodes --as="$SA_USER" 2>/dev/null || true)
  check_eq "node-inventory cannot delete Nodes" "$can_delete" "no"
else
  fail "node-inventory cannot delete Nodes" "node-inventory has the intended node access (ClusterRole and ClusterRoleBinding exist) so the denial is meaningful" "prerequisite missing"
fi

info "Checking the ClusterRole and ClusterRoleBinding objects..."

if kubectl get clusterrole "$CLUSTER_ROLE" >/dev/null 2>&1; then
  pass "ClusterRole $CLUSTER_ROLE exists"
else
  fail "ClusterRole $CLUSTER_ROLE exists" "resource exists / setup.sh has been run" "not found"
fi

cr_resources=$(kubectl get clusterrole "$CLUSTER_ROLE" \
  -o jsonpath='{range .rules[*]}{.resources[*]}{" "}{end}' 2>/dev/null || true)
cr_verbs=$(kubectl get clusterrole "$CLUSTER_ROLE" \
  -o jsonpath='{range .rules[*]}{.verbs[*]}{" "}{end}' 2>/dev/null || true)

check_contains "ClusterRole $CLUSTER_ROLE targets Nodes" "$cr_resources" "nodes"
check_contains "ClusterRole $CLUSTER_ROLE grants get" "$cr_verbs" "get"
check_contains "ClusterRole $CLUSTER_ROLE grants list" "$cr_verbs" "list"
check_contains "ClusterRole $CLUSTER_ROLE grants watch" "$cr_verbs" "watch"

if kubectl get clusterrole "$CLUSTER_ROLE" >/dev/null 2>&1; then
  if [[ "$cr_resources" == *"secrets"* || "$cr_resources" == *"pods"* ]]; then
    fail "ClusterRole $CLUSTER_ROLE does not grant access to Secrets or Pods" "no 'secrets' or 'pods' resources" "resources include 'secrets' or 'pods'"
  else
    pass "ClusterRole $CLUSTER_ROLE does not grant access to Secrets or Pods"
  fi
else
  fail "ClusterRole $CLUSTER_ROLE does not grant access to Secrets or Pods" "ClusterRole $CLUSTER_ROLE exists so its rules can be checked" "not found"
fi

if kubectl get clusterrolebinding "$CLUSTER_ROLE_BINDING" >/dev/null 2>&1; then
  pass "ClusterRoleBinding $CLUSTER_ROLE_BINDING exists"
else
  fail "ClusterRoleBinding $CLUSTER_ROLE_BINDING exists" "resource exists / setup.sh has been run" "not found"
fi

role_ref_kind=$(kubectl get clusterrolebinding "$CLUSTER_ROLE_BINDING" \
  -o jsonpath='{.roleRef.kind}' 2>/dev/null || true)
check_eq "ClusterRoleBinding $CLUSTER_ROLE_BINDING references a ClusterRole" "$role_ref_kind" "ClusterRole"

role_ref_name=$(kubectl get clusterrolebinding "$CLUSTER_ROLE_BINDING" \
  -o jsonpath='{.roleRef.name}' 2>/dev/null || true)
check_eq "ClusterRoleBinding $CLUSTER_ROLE_BINDING references $CLUSTER_ROLE" "$role_ref_name" "$CLUSTER_ROLE"

subject_kind=$(kubectl get clusterrolebinding "$CLUSTER_ROLE_BINDING" \
  -o jsonpath='{.subjects[?(@.name=="node-inventory")].kind}' 2>/dev/null || true)
check_eq "ClusterRoleBinding $CLUSTER_ROLE_BINDING binds a ServiceAccount" "$subject_kind" "ServiceAccount"

subject_ns=$(kubectl get clusterrolebinding "$CLUSTER_ROLE_BINDING" \
  -o jsonpath='{.subjects[?(@.name=="node-inventory")].namespace}' 2>/dev/null | head -n1 || true)
check_eq "ClusterRoleBinding binds node-inventory in $NS" "$subject_ns" "$NS"

info "Checking a real ServiceAccount token (optional if TokenRequest is unavailable)..."

TOKEN=$(kubectl -n "$NS" create token "$SA" 2>/dev/null || true)
if [[ -n "$TOKEN" ]]; then
  node_count=$(kubectl --token="$TOKEN" get nodes --request-timeout=10s --no-headers 2>/dev/null \
    | grep -c . || true)
  if [[ "${node_count:-0}" -ge 1 ]]; then
    pass "A real token for $SA can list Nodes ($node_count found)"
  else
    fail "A real token for $SA can list Nodes" "at least 1 Node listed" "0 Nodes listed"
  fi
else
  warn "Could not create a ServiceAccount token; skipping the live token check."
fi

summary
