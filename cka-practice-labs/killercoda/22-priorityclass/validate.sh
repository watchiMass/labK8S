#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

value=$(kubectl get priorityclass cka22-high-priority -o jsonpath='{.value}' 2>/dev/null || true)
check_eq "PriorityClass cka22-high-priority has value 1000" "$value" "1000"

value=$(kubectl get priorityclass cka22-high-priority -o jsonpath='{.preemptionPolicy}' 2>/dev/null || true)
check_eq "PriorityClass cka22-high-priority uses PreemptLowerPriority" "$value" "PreemptLowerPriority"

value=$(kubectl get priorityclass cka22-low-priority -o jsonpath='{.value}' 2>/dev/null || true)
check_eq "PriorityClass cka22-low-priority has value 10" "$value" "10"

value=$(kubectl get priorityclass cka22-low-priority -o jsonpath='{.preemptionPolicy}' 2>/dev/null || true)
check_eq "PriorityClass cka22-low-priority uses Never" "$value" "Never"

value=$(kubectl get pod critical-app -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "Pod critical-app is Running" "$value" "Running"

value=$(kubectl get pod critical-app -o jsonpath='{.spec.priorityClassName}' 2>/dev/null || true)
check_eq "Pod critical-app uses priorityClassName cka22-high-priority" "$value" "cka22-high-priority"

value=$(kubectl get pod critical-app -o jsonpath='{.spec.priority}' 2>/dev/null || true)
check_eq "Pod critical-app has priority 1000" "$value" "1000"

value=$(kubectl get pod background-job -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "Pod background-job is Running" "$value" "Running"

value=$(kubectl get pod background-job -o jsonpath='{.spec.priorityClassName}' 2>/dev/null || true)
check_eq "Pod background-job uses priorityClassName cka22-low-priority" "$value" "cka22-low-priority"

value=$(kubectl get pod background-job -o jsonpath='{.spec.priority}' 2>/dev/null || true)
check_eq "Pod background-job has priority 10" "$value" "10"

summary
