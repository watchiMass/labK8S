#!/usr/bin/env bash
# Validates the "Custom resource and operator" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a09
CRD=widgets.example.com

info "Validating the CRD, the operator, its RBAC and the reconciled ConfigMap..."

established=""
for _ in $(seq 1 30); do
  established=$(kubectl get crd "$CRD" \
    -o jsonpath='{.status.conditions[?(@.type=="Established")].status}' 2>/dev/null || true)
  [[ "$established" == "True" ]] && break
  sleep 2
done
check_eq "CRD widgets.example.com is Established" "$established" "True"

cr_message=$(kubectl -n "$NS" get widgets.example.com sample \
  -o jsonpath='{.spec.message}' 2>/dev/null || true)
check_eq "Widget sample exists with spec.message=hello" "$cr_message" "hello"

if kubectl -n "$NS" get serviceaccount widget-operator >/dev/null 2>&1; then
  pass "ServiceAccount widget-operator exists"
else
  fail "ServiceAccount widget-operator exists" "resource exists / setup.sh has been run" "not found"
fi

if kubectl -n "$NS" get role widget-operator >/dev/null 2>&1; then
  pass "Role widget-operator exists"
else
  fail "Role widget-operator exists" "resource exists / setup.sh has been run" "not found"
fi

if kubectl -n "$NS" get rolebinding widget-operator >/dev/null 2>&1; then
  pass "RoleBinding widget-operator exists"
else
  fail "RoleBinding widget-operator exists" "resource exists / setup.sh has been run" "not found"
fi

if kubectl -n "$NS" get deployment widget-operator >/dev/null 2>&1; then
  info "Waiting for Deployment widget-operator to roll out (up to 180 s)..."
  wait_deployment "$NS" widget-operator 180 || true
fi

operator_replicas=$(kubectl -n "$NS" get deployment widget-operator \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Operator Deployment has 1 replica" "$operator_replicas" "1"

operator_ready=$(kubectl -n "$NS" get deployment widget-operator \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Operator Deployment has 1 ready replica" "$operator_ready" "1"

# Give the reconciliation loop a short window to materialise the ConfigMap.
reconciled_message=""
for _ in $(seq 1 60); do
  reconciled_message=$(kubectl -n "$NS" get configmap widget-sample \
    -o jsonpath='{.data.message}' 2>/dev/null || true)
  [[ "$reconciled_message" == "hello" ]] && break
  sleep 2
done
check_eq "ConfigMap widget-sample exists with message=hello" "$reconciled_message" "hello"

summary
