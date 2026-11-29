#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-02

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "Pod logger is Running" "$value" "Running"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "Pod logger Ready condition is True" "$value" "True"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{range .spec.initContainers[*]}{.name}{"\n"}{end}' 2>/dev/null | grep -c . || true)
check_eq "Pod logger has exactly one init container" "$value" "1"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.initContainers[0].name}' 2>/dev/null || true)
check_eq "Sidecar init container is named log-agent" "$value" "log-agent"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.initContainers[0].image}' 2>/dev/null || true)
check_eq "Sidecar log-agent uses image busybox:1.36" "$value" "busybox:1.36"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.initContainers[0].restartPolicy}' 2>/dev/null || true)
check_eq "Sidecar log-agent has restartPolicy Always" "$value" "Always"

cmd_text=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.initContainers[0].command}' 2>/dev/null || true)
if [[ -z "$cmd_text" ]]; then
  cmd_text=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.initContainers[0].args}' 2>/dev/null || true)
fi
check_contains "Sidecar command runs tail" "$cmd_text" "tail"
check_contains "Sidecar command follows the log with -F" "$cmd_text" "-F"
check_contains "Sidecar command targets /var/log/app/app.log" "$cmd_text" "/var/log/app/app.log"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.containers[0].name}' 2>/dev/null || true)
check_eq "Main container is named app" "$value" "app"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.initContainers[0].volumeMounts[?(@.name=="log-volume")].mountPath}' 2>/dev/null || true)
matched=$(grep -Fx -m1 '/var/log/app' <<<"$value" || true)
check_eq "Sidecar mounts log-volume at /var/log/app" "$matched" "/var/log/app"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.containers[0].volumeMounts[?(@.name=="log-volume")].mountPath}' 2>/dev/null || true)
matched=$(grep -Fx -m1 '/var/log/app' <<<"$value" || true)
check_eq "Main container app mounts log-volume at /var/log/app" "$matched" "/var/log/app"

value=$(kubectl get pod logger -n "$NS" -o jsonpath='{.spec.volumes[?(@.name=="log-volume")].emptyDir}' 2>/dev/null || true)
check "Shared volume log-volume is an emptyDir" test -n "$value"

check "Sidecar log-agent produces logs" bash -c 'kubectl logs logger -n exercise-02 -c log-agent --tail=5 >/dev/null 2>&1'

summary
