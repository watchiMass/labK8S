#!/usr/bin/env bash
# Validates the "Access denied" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t09
SA="system:serviceaccount:$NS:report-runner"
info "Validating the RBAC permissions of ServiceAccount $NS/report-runner..."

for verb in get list; do
  result=$(kubectl auth can-i "$verb" pods --as="$SA" -n "$NS" 2>/dev/null || true)
  check_eq "ServiceAccount report-runner can $verb pods in $NS" "$result" "yes"
done

result=$(kubectl auth can-i get secrets --as="$SA" -n "$NS" 2>/dev/null || true)
check_eq "ServiceAccount report-runner cannot get secrets in $NS" "$result" "no"

result=$(kubectl auth can-i list pods --as="$SA" -n default 2>/dev/null || true)
check_eq "ServiceAccount report-runner cannot list pods in namespace default" "$result" "no"

ready=$(kubectl -n "$NS" get deployment reporter \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment reporter has 1 ready replica" "${ready:-0}" "1"

logs=$(kubectl -n "$NS" logs deployment/reporter --tail=100 2>/dev/null || true)
check_contains "reporter logs REPORT_OK" "$logs" "REPORT_OK"

summary
