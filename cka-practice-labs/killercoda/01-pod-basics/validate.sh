#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-01

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "Pod web is Running" "$value" "Running"

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.metadata.labels.app}' 2>/dev/null || true)
check_eq "Pod web has label app=web" "$value" "web"

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.metadata.labels.version}' 2>/dev/null || true)
check_eq "Pod web has label version=v1" "$value" "v1"

no_tier_label() {
  kubectl get pod web -n exercise-01 >/dev/null 2>&1 || return 1
  [[ -z "$(kubectl get pod web -n exercise-01 -o jsonpath='{.metadata.labels.tier}' 2>/dev/null)" ]]
}
check "Pod web has no tier label" no_tier_label

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.spec.containers[0].resources.requests.memory}' 2>/dev/null || true)
check_eq "Pod web requests 64Mi of memory" "$value" "64Mi"

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.spec.containers[0].resources.requests.cpu}' 2>/dev/null || true)
check_eq "Pod web requests 100m of CPU" "$value" "100m"

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.spec.containers[0].resources.limits.memory}' 2>/dev/null || true)
check_eq "Pod web limits memory to 128Mi" "$value" "128Mi"

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.spec.containers[0].resources.limits.cpu}' 2>/dev/null || true)
check_eq "Pod web limits CPU to 250m" "$value" "250m"

value=$(kubectl get pod web -n "$NS" -o jsonpath='{.status.podIP}' 2>/dev/null || true)
check "Pod web has an IP address" test -n "$value"

summary
