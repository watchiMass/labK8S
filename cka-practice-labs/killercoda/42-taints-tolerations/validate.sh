#!/usr/bin/env bash
# Validates the "Taints and Tolerations" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

taint=$(kubectl get node node01 \
  -o jsonpath='{range .spec.taints[*]}{.key}={.value}:{.effect}{"\n"}{end}' 2>/dev/null \
  | grep -Fx 'PERMISSION=granted:NoSchedule' || true)
check_eq "Node node01 has the taint PERMISSION=granted:NoSchedule" \
  "$taint" "PERMISSION=granted:NoSchedule"

phase=$(kubectl get pod node01-pod -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "Pod node01-pod is Running" "$phase" "Running"

node_name=$(kubectl get pod node01-pod -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
check_eq "Pod node01-pod is scheduled on node01" "$node_name" "node01"

label=$(kubectl get pod node01-pod -o jsonpath='{.metadata.labels.exercise}' 2>/dev/null || true)
check_eq "Pod node01-pod has the label exercise=cka-prep-42" "$label" "cka-prep-42"

toleration=$(kubectl get pod node01-pod \
  -o jsonpath='{range .spec.tolerations[*]}{.key}={.value}:{.effect}{"\n"}{end}' 2>/dev/null \
  | grep -Fx 'PERMISSION=granted:NoSchedule' || true)
check_eq "Pod node01-pod tolerates PERMISSION=granted:NoSchedule" \
  "$toleration" "PERMISSION=granted:NoSchedule"

summary
