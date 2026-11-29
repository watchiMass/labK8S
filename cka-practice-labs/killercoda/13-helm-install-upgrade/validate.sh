#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

check "Helm release web exists in exercise-13" helm status web -n exercise-13

deployment_count=$(kubectl get deployment -n exercise-13 --no-headers 2>/dev/null | wc -l | tr -d ' ')
check "At least one Deployment exists in exercise-13" test "$deployment_count" -gt 0

deployments=$(kubectl get deployment -n exercise-13 -o jsonpath='{range .items[*]}{.spec.replicas}{" "}{.status.readyReplicas}{"\n"}{end}' 2>/dev/null || true)
matched=$(awk '$1 == 2 && $2 == 2 { found = 1 } END { exit !found }' <<<"$deployments" && echo yes || true)
check_eq "A Deployment in exercise-13 has 2/2 ready replicas" "$matched" "yes"

pods=$(kubectl get pods -n exercise-13 --no-headers 2>/dev/null || true)
check "exercise-13 has pods" test -n "$pods"

summary
