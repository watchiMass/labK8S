#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-14

value=$(kubectl get deployment app -n "$NS" -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment app has 3 replicas" "$value" "3"

value=$(kubectl get deployment app -n "$NS" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment app has 3 ready replicas" "$value" "3"

value=$(kubectl get deployment app -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
check_eq "Deployment app runs image nginx:1.27" "$value" "nginx:1.27"

value=$(kubectl get deployment app -n "$NS" -o jsonpath='{.metadata.labels.env}' 2>/dev/null || true)
check_eq "Deployment app has label env=staging" "$value" "staging"

ports=$(kubectl get service app-svc -n "$NS" -o jsonpath='{range .spec.ports[*]}{.port}{"\n"}{end}' 2>/dev/null || true)
matched=$(grep -Fx -m1 '80' <<<"$ports" || true)
check_eq "Service app-svc exposes port 80" "$matched" "80"

summary
