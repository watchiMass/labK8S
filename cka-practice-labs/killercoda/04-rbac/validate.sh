#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

sa_cannot() {
  kubectl get serviceaccount dev-sa -n exercise-04 >/dev/null 2>&1 || return 1
  [[ "$(kubectl auth can-i "$@" --as=system:serviceaccount:exercise-04:dev-sa 2>/dev/null)" == "no" ]]
}

check "ServiceAccount dev-sa can list pods in exercise-04" bash -c '[[ "$(kubectl auth can-i list pods -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa 2>/dev/null)" == "yes" ]]'

check "ServiceAccount dev-sa cannot list pods in default" sa_cannot list pods -n default

check "ServiceAccount dev-sa can list nodes via the ClusterRoleBinding" bash -c '[[ "$(kubectl auth can-i list nodes --as=system:serviceaccount:exercise-04:dev-sa 2>/dev/null)" == "yes" ]]'

check "ServiceAccount dev-sa cannot delete services in exercise-04" sa_cannot delete services -n exercise-04

check "ServiceAccount dev-sa cannot delete deployments in exercise-04" sa_cannot delete deployments -n exercise-04

check "kubectl auth can-i --list works for dev-sa" bash -c 'kubectl auth can-i --list --as=system:serviceaccount:exercise-04:dev-sa -n exercise-04 >/dev/null 2>&1'

summary
