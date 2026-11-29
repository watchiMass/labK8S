#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-24

value=$(kubectl get priorityclass cka24-high-priority -o jsonpath='{.value}' 2>/dev/null || true)
check_eq "PriorityClass cka24-high-priority has value 999999999" "$value" "999999999"

value=$(kubectl get priorityclass cka24-high-priority -o jsonpath='{.description}' 2>/dev/null || true)
check_eq "PriorityClass cka24-high-priority has description 'Critical workload'" "$value" "Critical workload"

value=$(kubectl get priorityclass cka24-low-priority -o jsonpath='{.value}' 2>/dev/null || true)
check_eq "PriorityClass cka24-low-priority has value 10" "$value" "10"

value=$(kubectl -n "$NS" get deployment critical-app -o jsonpath='{.spec.template.spec.priorityClassName}' 2>/dev/null || true)
check_eq "Deployment critical-app uses cka24-high-priority" "$value" "cka24-high-priority"

value=$(kubectl -n "$NS" get deployment background-app -o jsonpath='{.spec.template.spec.priorityClassName}' 2>/dev/null || true)
check_eq "Deployment background-app uses cka24-low-priority" "$value" "cka24-low-priority"

count=$(kubectl -n "$NS" get pods -l app=critical-app --no-headers 2>/dev/null | wc -l | tr -d ' ')
check "A critical-app Pod exists" test "${count:-0}" -gt 0

value=$(kubectl -n "$NS" get pod -l app=critical-app -o jsonpath='{.items[0].status.phase}' 2>/dev/null || true)
check_eq "critical-app Pod is Running" "$value" "Running"

value=$(kubectl -n "$NS" get pod -l app=critical-app -o jsonpath='{.items[0].spec.priorityClassName}' 2>/dev/null || true)
check_eq "critical-app Pod uses cka24-high-priority" "$value" "cka24-high-priority"

value=$(kubectl -n "$NS" get pod -l app=critical-app -o jsonpath='{.items[0].spec.priority}' 2>/dev/null || true)
check_eq "critical-app Pod has priority 999999999" "$value" "999999999"

count=$(kubectl -n "$NS" get pods -l app=background-app --no-headers 2>/dev/null | wc -l | tr -d ' ')
check "A background-app Pod exists" test "${count:-0}" -gt 0

value=$(kubectl -n "$NS" get pod -l app=background-app -o jsonpath='{.items[0].status.phase}' 2>/dev/null || true)
check_eq "background-app Pod is Running" "$value" "Running"

value=$(kubectl -n "$NS" get pod -l app=background-app -o jsonpath='{.items[0].spec.priorityClassName}' 2>/dev/null || true)
check_eq "background-app Pod uses cka24-low-priority" "$value" "cka24-low-priority"

value=$(kubectl -n "$NS" get pod -l app=background-app -o jsonpath='{.items[0].spec.priority}' 2>/dev/null || true)
check_eq "background-app Pod has priority 10" "$value" "10"

summary
