#!/usr/bin/env bash
# Validates the "Scoped RBAC for a developer" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a01
USER_NAME=dev-alice

info "Checking the effective permissions of $USER_NAME in $NS..."

can_get=$(kubectl auth can-i get pods --as="$USER_NAME" -n "$NS" 2>/dev/null || true)
check_eq "dev-alice can get Pods in $NS" "$can_get" "yes"

can_list=$(kubectl auth can-i list pods --as="$USER_NAME" -n "$NS" 2>/dev/null || true)
check_eq "dev-alice can list Pods in $NS" "$can_list" "yes"

grants_ok=0
if [[ "$can_get" == "yes" && "$can_list" == "yes" ]]; then
  grants_ok=1
fi

if [[ "$grants_ok" -eq 1 ]]; then
  can_secrets=$(kubectl auth can-i get secrets --as="$USER_NAME" -n "$NS" 2>/dev/null || true)
  check_eq "dev-alice cannot get Secrets in $NS" "$can_secrets" "no"
else
  fail "dev-alice cannot get Secrets in $NS" "dev-alice has pod access (Role and RoleBinding exist) so the denial is meaningful" "prerequisite missing"
fi

if [[ "$grants_ok" -eq 1 ]]; then
  can_create=$(kubectl auth can-i create pods --as="$USER_NAME" -n "$NS" 2>/dev/null || true)
  check_eq "dev-alice cannot create Pods in $NS" "$can_create" "no"
else
  fail "dev-alice cannot create Pods in $NS" "dev-alice has pod access (Role and RoleBinding exist) so the denial is meaningful" "prerequisite missing"
fi

if [[ "$grants_ok" -eq 1 ]]; then
  can_delete=$(kubectl auth can-i delete pods --as="$USER_NAME" -n "$NS" 2>/dev/null || true)
  check_eq "dev-alice cannot delete Pods in $NS" "$can_delete" "no"
else
  fail "dev-alice cannot delete Pods in $NS" "dev-alice has pod access (Role and RoleBinding exist) so the denial is meaningful" "prerequisite missing"
fi

if [[ "$grants_ok" -eq 1 ]]; then
  can_other=$(kubectl auth can-i list pods --as="$USER_NAME" -n default 2>/dev/null || true)
  check_eq "dev-alice cannot list Pods in namespace default" "$can_other" "no"
else
  fail "dev-alice cannot list Pods in namespace default" "dev-alice has pod access (Role and RoleBinding exist) so the denial is meaningful" "prerequisite missing"
fi

info "Checking the Role and RoleBinding objects..."

if kubectl -n "$NS" get role pod-reader >/dev/null 2>&1; then
  pass "Role pod-reader exists in $NS"
else
  fail "Role pod-reader exists in $NS" "resource exists / setup.sh has been run" "not found"
fi

role_resources=$(kubectl -n "$NS" get role pod-reader \
  -o jsonpath='{range .rules[*]}{.resources[*]}{" "}{end}' 2>/dev/null || true)
role_verbs=$(kubectl -n "$NS" get role pod-reader \
  -o jsonpath='{range .rules[*]}{.verbs[*]}{" "}{end}' 2>/dev/null || true)

check_contains "Role pod-reader targets Pods" "$role_resources" "pods"
check_contains "Role pod-reader grants get" "$role_verbs" "get"
check_contains "Role pod-reader grants list" "$role_verbs" "list"

if kubectl -n "$NS" get role pod-reader >/dev/null 2>&1; then
  if [[ "$role_resources" == *"secrets"* ]]; then
    fail "Role pod-reader does not grant access to Secrets" "no 'secrets' resource" "resources include 'secrets'"
  else
    pass "Role pod-reader does not grant access to Secrets"
  fi
else
  fail "Role pod-reader does not grant access to Secrets" "Role pod-reader exists so its rules can be checked" "not found"
fi

if kubectl -n "$NS" get rolebinding alice-pod-reader >/dev/null 2>&1; then
  pass "RoleBinding alice-pod-reader exists in $NS"
else
  fail "RoleBinding alice-pod-reader exists in $NS" "resource exists / setup.sh has been run" "not found"
fi

role_ref_kind=$(kubectl -n "$NS" get rolebinding alice-pod-reader \
  -o jsonpath='{.roleRef.kind}' 2>/dev/null || true)
check_eq "RoleBinding alice-pod-reader references a Role" "$role_ref_kind" "Role"

role_ref_name=$(kubectl -n "$NS" get rolebinding alice-pod-reader \
  -o jsonpath='{.roleRef.name}' 2>/dev/null || true)
check_eq "RoleBinding alice-pod-reader references Role pod-reader" "$role_ref_name" "pod-reader"

subject_kind=$(kubectl -n "$NS" get rolebinding alice-pod-reader \
  -o jsonpath='{.subjects[?(@.name=="dev-alice")].kind}' 2>/dev/null || true)
check_eq "RoleBinding alice-pod-reader binds the User dev-alice" "$subject_kind" "User"

summary
