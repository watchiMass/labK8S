#!/usr/bin/env bash
# Validates the "HPA" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=autoscale
HPA=apache-server

check_eq "HPA apache-server targets Deployment apache-deployment" \
  "$(kubectl -n "$NS" get hpa "$HPA" -o jsonpath='{.spec.scaleTargetRef.name}' 2>/dev/null || true)" \
  "apache-deployment"

check_eq "HPA apache-server has minReplicas 1" \
  "$(kubectl -n "$NS" get hpa "$HPA" -o jsonpath='{.spec.minReplicas}' 2>/dev/null || true)" \
  "1"

check_eq "HPA apache-server has maxReplicas 4" \
  "$(kubectl -n "$NS" get hpa "$HPA" -o jsonpath='{.spec.maxReplicas}' 2>/dev/null || true)" \
  "4"

check_eq "HPA apache-server targets 50% average CPU utilization" \
  "$(kubectl -n "$NS" get hpa "$HPA" -o jsonpath='{.spec.metrics[0].resource.target.averageUtilization}' 2>/dev/null || true)" \
  "50"

check_eq "HPA apache-server uses a 30-second scale-down stabilization window" \
  "$(kubectl -n "$NS" get hpa "$HPA" -o jsonpath='{.spec.behavior.scaleDown.stabilizationWindowSeconds}' 2>/dev/null || true)" \
  "30"

summary
