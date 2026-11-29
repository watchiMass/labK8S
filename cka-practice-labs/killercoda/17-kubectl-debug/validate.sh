#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-17

# Part A: automated checks.
value=$(kubectl -n "$NS" get pod broken-app -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "Pod broken-app is Running" "$value" "Running"

value=$(kubectl -n "$NS" get pod broken-app \
  -o jsonpath='{range .spec.ephemeralContainers[*]}{.image}{"|"}{.targetContainerName}{"\n"}{end}' \
  2>/dev/null || true)
check_contains "A busybox:1.36 debug container targets broken-app" "$value" "busybox:1.36|broken-app"

# Part B is manual; report any leftover node debug Pods informationally.
node_debug=$(kubectl get pods -A \
  -o jsonpath='{range .items[*]}{.metadata.namespace}{"/"}{.metadata.name}{"\n"}{end}' \
  2>/dev/null | grep '/node-debugger-' || true)
if [[ -n "$node_debug" ]]; then
  info "Node debug pod(s) detected: ${node_debug//$'\n'/ }"
else
  info "No node-debugger-* pod remains (it may have been deleted at the end of the session)."
fi
info "Part B is manual: in the node debug session run 'chroot /host' and 'systemctl status kubelet'."

summary
