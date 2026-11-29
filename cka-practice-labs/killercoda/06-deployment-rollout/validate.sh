#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-06

value=$(kubectl get deployment webapp -n "$NS" -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment webapp has 3 replicas" "$value" "3"

value=$(kubectl get deployment webapp -n "$NS" -o jsonpath='{.spec.strategy.type}' 2>/dev/null || true)
check_eq "Deployment webapp uses the RollingUpdate strategy" "$value" "RollingUpdate"

value=$(kubectl get deployment webapp -n "$NS" -o jsonpath='{.spec.strategy.rollingUpdate.maxSurge}' 2>/dev/null || true)
check_eq "Deployment webapp sets maxSurge to 1" "$value" "1"

value=$(kubectl get deployment webapp -n "$NS" -o jsonpath='{.spec.strategy.rollingUpdate.maxUnavailable}' 2>/dev/null || true)
check_eq "Deployment webapp sets maxUnavailable to 0" "$value" "0"

value=$(kubectl get deployment webapp -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
check_eq "Deployment webapp runs image nginx:1.28" "$value" "nginx:1.28"

value=$(kubectl get deployment webapp -n "$NS" -o jsonpath='{.metadata.annotations.kubernetes\.io/change-cause}' 2>/dev/null || true)
check "Deployment webapp has a change-cause annotation" test -n "$value"

value=$(kubectl get deployment webapp -n "$NS" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment webapp has 3 ready replicas" "$value" "3"

summary
