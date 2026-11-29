#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-32

value=$(kubectl -n "$NS" get deployment payments -o jsonpath='{.spec.template.metadata.labels.app}' 2>/dev/null || true)
check_eq "Deployment payments Pod template has label app=payments" "$value" "payments"

value=$(kubectl -n "$NS" get deployment payments -o jsonpath='{.spec.selector.matchLabels.app}' 2>/dev/null || true)
check_eq "Deployment payments selects app=payments" "$value" "payments"

value=$(kubectl -n "$NS" get service payments -o jsonpath='{.spec.selector.app}' 2>/dev/null || true)
check_eq "Service payments selects app=payments" "$value" "payments"

value=$(kubectl -n "$NS" get service payments \
  -o jsonpath='{range .spec.ports[*]}{.port}{"|"}{.targetPort}{"\n"}{end}' 2>/dev/null || true)
check "Service payments maps port 80 to targetPort 80" \
  bash -c 'printf "%s\n" "$1" | grep -Fxq "80|80"' _ "$value"

value=$(kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=payments -o json 2>/dev/null \
  | python3 -c '
import json, sys
items = json.load(sys.stdin)["items"]
ready = {
    address
    for slice in items
    for endpoint in slice.get("endpoints", [])
    if endpoint.get("conditions", {}).get("ready") is True
    for address in endpoint.get("addresses", [])
}
print(len(ready))
' 2>/dev/null || true)
check_eq "EndpointSlices for payments contain exactly 2 ready addresses" "$value" "2"

check "payments resolves from the netcheck Pod" \
  kubectl exec netcheck -n "$NS" -- nslookup payments.exercise-32.svc.cluster.local

value=$(kubectl exec netcheck -n "$NS" -- \
  wget -qO- -T 3 http://payments.exercise-32.svc.cluster.local 2>/dev/null || true)
check_contains "netcheck receives 'Welcome to nginx' from payments" "$value" "Welcome to nginx"

summary
