#!/usr/bin/env bash
# Validates the "Kustomize production overlay" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a08
BASE="$SCRIPT_DIR/base/deployment.yaml"

info "Validating the live prod-web resources and the untouched base..."

# The base must stay generic: the overlay is where the customisation lives.
if [[ -f "$BASE" ]]; then
  base_image=$(grep -E '^[[:space:]]*image:' "$BASE" | head -n1 | awk '{print $2}')
  check_eq "Base Deployment still uses nginx:1.25-alpine" "$base_image" "nginx:1.25-alpine"

  base_replicas=$(awk '/^[[:space:]]*replicas:/ {print $2; exit}' "$BASE")
  check_eq "Base Deployment still has 1 replica" "$base_replicas" "1"
else
  fail "base/deployment.yaml exists" "resource exists; the base must not be removed" "not found"
fi

if kubectl -n "$NS" get deployment prod-web >/dev/null 2>&1; then
  info "Waiting for Deployment prod-web to roll out (up to 180 s)..."
  wait_deployment "$NS" prod-web 180 || true
fi

image=$(kubectl -n "$NS" get deployment prod-web \
  -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
check_eq "Deployment prod-web runs nginx:1.27-alpine" "$image" "nginx:1.27-alpine"

replicas=$(kubectl -n "$NS" get deployment prod-web \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment prod-web has 3 replicas" "$replicas" "3"

ready_replicas=$(kubectl -n "$NS" get deployment prod-web \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment prod-web has 3 ready replicas" "$ready_replicas" "3"

deployment_tier=$(kubectl -n "$NS" get deployment prod-web \
  -o jsonpath='{.metadata.labels.tier}' 2>/dev/null || true)
check_eq "Deployment prod-web carries the label tier=frontend" "$deployment_tier" "frontend"

template_tier=$(kubectl -n "$NS" get deployment prod-web \
  -o jsonpath='{.spec.template.metadata.labels.tier}' 2>/dev/null || true)
check_eq "Deployment prod-web Pod template carries tier=frontend" "$template_tier" "frontend"

service_tier=$(kubectl -n "$NS" get service prod-web \
  -o jsonpath='{.metadata.labels.tier}' 2>/dev/null || true)
check_eq "Service prod-web carries the label tier=frontend" "$service_tier" "frontend"

labelled_pods=$(kubectl -n "$NS" get pods -l tier=frontend --no-headers 2>/dev/null \
  | wc -l | tr -d ' ')
if [[ "$labelled_pods" -ge 3 ]]; then
  pass "3 running Pods carry the label tier=frontend ($labelled_pods found)"
else
  fail "3 Pods carry the label tier=frontend" ">= 3" "$labelled_pods"
fi

summary
