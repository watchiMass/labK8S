#!/usr/bin/env bash
# Validates the "Scheduling stall" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t06
info "Validating the kube-scheduler and the pending-app Deployment..."

sched_pod=$(kubectl -n kube-system get pods -l component=kube-scheduler \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
if [[ -z "$sched_pod" ]]; then
  fail "kube-scheduler static Pod exists in kube-system" "a Pod matching label component=kube-scheduler" "not found"
else
  sched_ready=$(kubectl -n kube-system get pod "$sched_pod" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  check_eq "kube-scheduler static Pod $sched_pod is Ready" "$sched_ready" "True"
fi

ready=$(kubectl -n "$NS" get deployment pending-app \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment pending-app has 1 ready replica" "${ready:-0}" "1"

phase=$(kubectl -n "$NS" get pods -l app=pending-app \
  -o jsonpath='{.items[0].status.phase}' 2>/dev/null || true)
check_eq "The pending-app Pod is Running" "$phase" "Running"

summary
