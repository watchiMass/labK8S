#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-20
BASE=exercise-20-baseline
AUDIT=exercise-20-audit

label_value() {
  kubectl get namespace "$1" \
    -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/'"$2"'}' 2>/dev/null || true
}

namespace_exists() {
  kubectl get namespace "$1" >/dev/null 2>&1
}

namespace_has_no_enforce() {
  namespace_exists "$AUDIT" || return 1
  [[ -z "$(label_value "$AUDIT" enforce)" ]]
}

privileged_rejected() {
  local ns="$1" pod="$2"
  namespace_exists "$ns" || return 1
  ! kubectl run "$pod" --image=nginx:1.28 --privileged -n "$ns" --dry-run=server >/dev/null 2>&1
}

value=$(label_value "$NS" enforce)
check_eq "Namespace $NS enforces restricted" "$value" "restricted"

value=$(label_value "$BASE" enforce)
check_eq "Namespace $BASE enforces baseline" "$value" "baseline"

value=$(label_value "$AUDIT" audit)
check_eq "Namespace $AUDIT audits restricted" "$value" "restricted"

value=$(label_value "$AUDIT" warn)
check_eq "Namespace $AUDIT warns on restricted" "$value" "restricted"

check "Namespace $AUDIT has no enforce label" namespace_has_no_enforce

kubectl -n "$BASE" wait --for=condition=Ready pod/safe-pod --timeout=120s >/dev/null 2>&1 || true
check "Pod safe-pod is Ready" pod_ready "$BASE" safe-pod

value=$(kubectl -n "$BASE" get pod safe-pod -o jsonpath='{.spec.securityContext.runAsNonRoot}' 2>/dev/null || true)
check_eq "Pod safe-pod sets runAsNonRoot: true" "$value" "true"

value=$(kubectl -n "$BASE" get pod safe-pod -o jsonpath='{.spec.securityContext.runAsUser}' 2>/dev/null || true)
check_eq "Pod safe-pod sets runAsUser: 1000" "$value" "1000"

kubectl -n "$AUDIT" wait --for=condition=Ready pod/audit-pod --timeout=120s >/dev/null 2>&1 || true
value=$(pod_phase "$AUDIT" audit-pod)
check_eq "Pod audit-pod is Running" "$value" "Running"

check "Privileged Pod is rejected in $NS (restricted)" privileged_rejected "$NS" rogue-check
check "Privileged Pod is rejected in $BASE (baseline)" privileged_rejected "$BASE" priv-check

info "The warning and audit log for the audit part still need to be observed manually."

summary
