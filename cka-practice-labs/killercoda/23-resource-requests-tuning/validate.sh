#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

deploy_json=$(kubectl -n exercise-23 get deployment -o json 2>/dev/null || true)

count=$(printf '%s' "$deploy_json" \
  | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["items"]))' 2>/dev/null || true)
check_eq "Exactly one Deployment exists in exercise-23" "$count" "1"

read -r replicas available cpu mem < <(printf '%s' "$deploy_json" | python3 -c '
import json, sys
items = json.load(sys.stdin)["items"]
if not items:
    sys.exit(1)
d = items[0]
requests = d["spec"]["template"]["spec"]["containers"][0]["resources"]["requests"]
print(d["spec"]["replicas"], d.get("status", {}).get("availableReplicas", 0), requests["cpu"], requests["memory"])
' 2>/dev/null || true)

check_eq "Deployment has 3 replicas" "$replicas" "3"
check_eq "Deployment has 3 available replicas" "$available" "3"

cpu_m=$(python3 -c '
import sys
from decimal import Decimal
v = sys.argv[1]
print(int(Decimal(v[:-1]) if v.endswith("m") else Decimal(v) * 1000))
' "$cpu" 2>/dev/null || true)
check "CPU request is above 0 and below 500m" \
  bash -c '[[ "${1:-0}" =~ ^[0-9]+$ && "${1:-0}" -gt 0 && "${1:-0}" -lt 500 ]]' _ "$cpu_m"

mem_b=$(python3 -c '
import sys
from decimal import Decimal
v = sys.argv[1]
factors = {"Ki": 1024, "Mi": 1024 ** 2, "Gi": 1024 ** 3}
unit = next((u for u in factors if v.endswith(u)), None)
print(int(Decimal(v[:-len(unit)]) * factors[unit]) if unit else int(Decimal(v)))
' "$mem" 2>/dev/null || true)
check "Memory request is above 0 and below 512Mi" \
  bash -c '[[ "${1:-0}" =~ ^[0-9]+$ && "${1:-0}" -gt 0 && "${1:-0}" -lt 536870912 ]]' _ "$mem_b"

pods=$(kubectl -n exercise-23 get pods --no-headers 2>/dev/null | wc -l | tr -d ' ')
check_eq "Namespace exercise-23 has 3 Pods" "$pods" "3"

running=$(kubectl -n exercise-23 get pods \
  -o jsonpath='{range .items[*]}{.status.phase}{"\n"}{end}' 2>/dev/null | grep -c '^Running$' || true)
check_eq "All Pods in exercise-23 are Running" "$running" "3"

summary
