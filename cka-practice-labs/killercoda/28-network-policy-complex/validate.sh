#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

for namespace in frontend backend database; do
  pods=$(kubectl -n "$namespace" get pods --no-headers 2>/dev/null | wc -l | tr -d ' ')
  nonrunning=$(kubectl -n "$namespace" get pods \
    -o jsonpath='{range .items[*]}{.status.phase}{"\n"}{end}' 2>/dev/null \
    | awk 'NF && $0 != "Running" {n++} END {print n + 0}')
  check "Pods in namespace $namespace exist and are Running" \
    bash -c '[[ "${1:-0}" -gt 0 && "${2:-0}" -eq 0 ]]' _ "$pods" "$nonrunning"

  check "DNS resolution works from namespace $namespace" \
    kubectl exec -n "$namespace" "deployment/$namespace" -- \
    nslookup kubernetes.default.svc.cluster.local
done

check "frontend reaches backend on port 8080" \
  bash -c 'kubectl exec -n frontend deployment/frontend -- wget -qO- -T 5 http://backend-svc.backend.svc.cluster.local:8080 | grep -Fxq backend'

# BusyBox nc has no -z option: send a Redis PING followed by QUIT and look for PONG.
redis_ping() {
  local namespace="$1" output
  output="$(kubectl exec -n "$namespace" "deployment/$namespace" -- \
    sh -c 'printf "PING\r\nQUIT\r\n" | timeout 5 nc -w 3 database-svc.database.svc.cluster.local 6379' \
    2>/dev/null || true)"
  grep -q 'PONG' <<< "$output"
}

deployment_ready() {
  local ns="$1" name="$2" ready
  ready=$(kubectl -n "$ns" get deployment "$name" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
  [[ "${ready:-0}" -gt 0 ]]
}

service_has_ready_endpoints() {
  local ns="$1" svc="$2" addresses
  addresses=$(kubectl -n "$ns" get endpoints "$svc" \
    -o jsonpath='{range .subsets[*]}{range .addresses[*]}{.ip}{"\n"}{end}{end}' 2>/dev/null || true)
  [[ -n "$addresses" ]]
}

frontend_database_blocked() {
  deployment_ready frontend frontend || return 1
  service_has_ready_endpoints database database-svc || return 1
  ! redis_ping frontend
}

backend_frontend_blocked() {
  deployment_ready backend backend || return 1
  service_has_ready_endpoints frontend frontend-svc || return 1
  ! kubectl exec -n backend deployment/backend -- \
      wget -qO- -T 3 http://frontend-svc.frontend.svc.cluster.local:8080 >/dev/null 2>&1
}

check "backend reaches the database on port 6379" redis_ping backend
check "frontend is blocked from the database" frontend_database_blocked
check "backend is blocked from the frontend" backend_frontend_blocked

summary
