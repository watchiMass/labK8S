#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-16

value=$(kubectl get hpa load-app-hpa -n "$NS" -o jsonpath='{.spec.scaleTargetRef.name}' 2>/dev/null || true)
check_eq "HPA load-app-hpa targets Deployment load-app" "$value" "load-app"

value=$(kubectl get hpa load-app-hpa -n "$NS" -o jsonpath='{.spec.minReplicas}' 2>/dev/null || true)
check_eq "HPA load-app-hpa has minReplicas 1" "$value" "1"

value=$(kubectl get hpa load-app-hpa -n "$NS" -o jsonpath='{.spec.maxReplicas}' 2>/dev/null || true)
check_eq "HPA load-app-hpa has maxReplicas 5" "$value" "5"

value=$(kubectl get hpa load-app-hpa -n "$NS" -o jsonpath='{.spec.metrics[0].resource.target.type}' 2>/dev/null || true)
check_eq "HPA load-app-hpa uses target type Utilization" "$value" "Utilization"

value=$(kubectl get hpa load-app-hpa -n "$NS" -o jsonpath='{.spec.metrics[0].resource.target.averageUtilization}' 2>/dev/null || true)
check_eq "HPA load-app-hpa targets 50% average utilization" "$value" "50"

value=$(kubectl get deployment load-app -n "$NS" -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check "Deployment load-app has at least 1 replica" test "${value:-0}" -ge 1

value=$(kubectl get deployment load-app -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].resources.requests.cpu}' 2>/dev/null || true)
check_eq "Deployment load-app requests 50m of CPU" "$value" "50m"

value=$(kubectl get deployment load-app -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].resources.limits.cpu}' 2>/dev/null || true)
check_eq "Deployment load-app limits CPU to 100m" "$value" "100m"

ports=$(kubectl get service load-svc -n "$NS" -o jsonpath='{range .spec.ports[*]}{.port}{"\n"}{end}' 2>/dev/null || true)
matched=$(grep -Fx -m1 '80' <<<"$ports" || true)
check_eq "Service load-svc exposes port 80" "$matched" "80"

pods=$(kubectl get pods -n "$NS" --no-headers 2>/dev/null || true)
check "exercise-16 has pods" test -n "$pods"

summary
