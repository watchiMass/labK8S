#!/usr/bin/env bash
# Validates the "PriorityClass" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

priority_class=$(kubectl -n priority get deployment busybox-logger \
  -o jsonpath='{.spec.template.spec.priorityClassName}' 2>/dev/null || true)
check_eq "Deployment busybox-logger uses priorityClassName high-priority" \
  "$priority_class" "high-priority"

check "PriorityClass high-priority exists" kubectl get priorityclass high-priority

pc_values=$(kubectl get priorityclass \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.value}{"\n"}{end}' 2>/dev/null || true)
high_value=$(printf '%s\n' "$pc_values" | awk '$1 == "high-priority" && NF >= 2 { print $2; exit }')
highest_other=$(printf '%s\n' "$pc_values" | awk '
  $1 != "high-priority" && $1 != "system-node-critical" && $1 != "system-cluster-critical" && NF >= 2 {
    if ($2 + 0 > max) max = $2 + 0
    n++
  }
  END { if (n > 0) print max - 1 }
')
check "PriorityClass high-priority is exactly one below the highest other user-defined class" \
  bash -c '[[ -n "$1" && -n "$2" && "$1" == "$2" ]]' _ "$high_value" "$highest_other"

summary
