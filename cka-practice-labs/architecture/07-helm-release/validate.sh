#!/usr/bin/env bash
# Validates the "Helm release lifecycle" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
ensure_helm

NS=cka-a07

info "Validating release $NS/storefront, its history and its Deployment..."

status_out=$(helm -n "$NS" status storefront 2>/dev/null || true)
status=$(printf '%s\n' "$status_out" | awk '/^STATUS:/ {print $2; exit}')
check_eq "Release storefront is deployed" "$status" "deployed"

revision=$(printf '%s\n' "$status_out" | awk '/^REVISION:/ {print $2; exit}')
check_eq "Current release revision is 3" "$revision" "3"

history_out=$(helm -n "$NS" history storefront 2>/dev/null || true)
history_count=$(printf '%s\n' "$history_out" \
  | awk 'NR > 1 && NF {count++} END {print count + 0}')
if [[ "$history_count" -ge 3 ]]; then
  pass "Release history contains at least 3 revisions ($history_count found)"
else
  fail "Release history contains $history_count revision(s), expected at least 3"
fi

values_yaml=$(helm -n "$NS" get values storefront 2>/dev/null || true)
replica_value=$(printf '%s\n' "$values_yaml" | awk '$1 == "replicaCount:" {print $2; exit}')
check_eq "Release values set replicaCount to 2" "$replica_value" "2"

image=$(kubectl -n "$NS" get deployment storefront \
  -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
check_eq "Deployment storefront runs nginx:1.27-alpine" "$image" "nginx:1.27-alpine"

if kubectl -n "$NS" get deployment storefront >/dev/null 2>&1; then
  info "Waiting for Deployment storefront to roll out (up to 180 s)..."
  wait_deployment "$NS" storefront 180 || true
fi

spec_replicas=$(kubectl -n "$NS" get deployment storefront \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment storefront has 2 replicas" "$spec_replicas" "2"

ready_replicas=$(kubectl -n "$NS" get deployment storefront \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment storefront has 2 ready replicas" "$ready_replicas" "2"

summary
