#!/usr/bin/env bash
# Validates the "Catalog rollout blocked" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t04

info "Validating Deployment catalog and its rollout..."

replicas=$(kubectl -n "$NS" get deployment catalog \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment catalog keeps 2 replicas" "$replicas" "2"

image=$(kubectl -n "$NS" get deployment catalog \
  -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
check_eq "Deployment catalog uses the approved image nginx:1.27-alpine" \
  "$image" "nginx:1.27-alpine"

if wait_deployment "$NS" catalog 90; then
  pass "Deployment catalog is 2/2 Ready"
else
  fail "Deployment catalog becomes 2/2 Ready" "readyReplicas=2" "not ready within 90 s"
fi

pull_error_pods() {
  kubectl -n "$NS" get pods \
    -o jsonpath='{range .items[*]}{.metadata.name}{" "}{range .status.containerStatuses[*]}{.state.waiting.reason}{" "}{end}{"\n"}{end}' 2>/dev/null \
    | awk '/ImagePullBackOff|ErrImagePull/ {print $1}'
}
no_pull_errors() { [[ -z "$(pull_error_pods)" ]]; }
wait_until 30 no_pull_errors || true
catalog_pods=$(kubectl -n "$NS" get pods -l app=catalog -o name 2>/dev/null || true)
if [[ -n "$catalog_pods" ]]; then
  check_eq "No Pod is in ImagePullBackOff or ErrImagePull" "$(pull_error_pods)" ""
else
  fail "No Pod is in ImagePullBackOff or ErrImagePull" "at least one Pod of Deployment catalog to inspect" "not found"
fi

summary
