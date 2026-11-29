#!/usr/bin/env bash
# Validates the "External endpoints" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

EXT=cka-n02-ext
NS=cka-n02
TARGET_FILE="$SCRIPT_DIR/target-ip.txt"

info "Validating Service $NS/external-api and its manual EndpointSlice..."

# --- Service definition ----------------------------------------------------
svc_type=$(kubectl -n "$NS" get service external-api \
  -o jsonpath='{.spec.type}' 2>/dev/null || true)
check_eq "Service external-api exists and is of type ClusterIP" "$svc_type" "ClusterIP"

svc_port=$(kubectl -n "$NS" get service external-api \
  -o jsonpath='{.spec.ports[0].port}' 2>/dev/null || true)
check_eq "Service external-api exposes port 80" "$svc_port" "80"

selector=$(kubectl -n "$NS" get service external-api \
  -o jsonpath='{.spec.selector}' 2>/dev/null || true)
svc_exists=$(kubectl -n "$NS" get service external-api -o name 2>/dev/null || true)
if [[ -z "$svc_exists" ]]; then
  fail "Service external-api has no selector" "Service exists with an empty selector" "Service not found"
elif [[ -z "$selector" ]]; then
  pass "Service external-api has no selector"
else
  fail "Service external-api has no selector" "selector empty" "$selector"
fi

# --- Target Pod IP ---------------------------------------------------------
target_ip=$(cat "$TARGET_FILE" 2>/dev/null || true)
if [[ -z "$target_ip" ]]; then
  fail "Target Pod IP file $TARGET_FILE is present" "file exists / setup.sh has been run" "not found"
fi

# --- EndpointSlice ---------------------------------------------------------
slice_count=$(kubectl -n "$NS" get endpointslices \
  -l 'kubernetes.io/service-name=external-api' -o name 2>/dev/null \
  | wc -l | tr -d ' ')
if [[ "${slice_count:-0}" -ge 1 ]]; then
  pass "An EndpointSlice labelled kubernetes.io/service-name=external-api exists"
else
  fail "An EndpointSlice labelled kubernetes.io/service-name=external-api exists" "at least 1 EndpointSlice" "${slice_count:-0} EndpointSlice(s)"
fi

addresses=$(kubectl -n "$NS" get endpointslices \
  -l 'kubernetes.io/service-name=external-api' \
  -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]}{"\n"}{end}' 2>/dev/null \
  | sed '/^$/d' | sort -u || true)
addr_count=$(printf '%s\n' "$addresses" | sed '/^$/d' | wc -l | tr -d ' ')

if [[ -n "$target_ip" ]]; then
  if [[ "${addr_count:-0}" -eq 1 && "$addresses" == "$target_ip" ]]; then
    pass "EndpointSlice contains exactly the target Pod IP $target_ip"
  else
    fail "EndpointSlice addresses match exactly the target Pod IP" "only $target_ip" "${addresses:-none}"
  fi
fi

# --- Behaviour -------------------------------------------------------------
http_code=$(timeout 20 kubectl -n "$NS" exec client -- \
  curl -fsS --max-time 5 -o /dev/null -w '%{http_code}' \
  "http://external-api.$NS.svc.cluster.local/" 2>/dev/null || true)
check_eq "Pod client receives HTTP 200 from external-api" "$http_code" "200"

# --- The simulated external workload must still be healthy -----------------
ext_ready=$(kubectl -n "$EXT" get deployment mock-external \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment mock-external still has 1 ready replica" "$ext_ready" "1"

summary
