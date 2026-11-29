#!/usr/bin/env bash
# Validates the "Ingress policy" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

APP=cka-n05
MON=cka-n05-mon
HOST="api.$APP.svc.cluster.local"

info "Validating NetworkPolicy api-allow and the connectivity behaviour..."

policy_name=$(kubectl -n "$APP" get networkpolicy api-allow \
  -o jsonpath='{.metadata.name}' 2>/dev/null || true)
check_eq "NetworkPolicy api-allow exists in $APP" "$policy_name" "api-allow"

svc_ip=$(kubectl -n "$APP" get service api \
  -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
if [[ -z "$svc_ip" ]]; then
  fail "Service api exists in namespace $APP" "resource exists / setup.sh has been run" "not found"
fi

# --- frontend (allowed) ----------------------------------------------------
body=$(timeout 20 kubectl -n "$APP" exec frontend -- \
  wget -q -O - -T 5 "http://$HOST/" 2>/dev/null | tr -d '\r\n' || true)
check_contains "Pod frontend receives 'api' from $HOST" "$body" "api"

# --- monitor (allowed) -----------------------------------------------------
body=$(timeout 20 kubectl -n "$MON" exec monitor -- \
  wget -q -O - -T 5 "http://$HOST/" 2>/dev/null | tr -d '\r\n' || true)
check_contains "Pod monitor (labelled namespace) receives 'api' from $HOST" "$body" "api"

# --- other (denied) --------------------------------------------------------
api_endpoints=$(endpoint_count "$APP" api)
other_ready=$(kubectl -n "$APP" get pod other \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
if [[ -z "$policy_name" || "${api_endpoints:-0}" -lt 1 || "$other_ready" != "True" ]]; then
  fail "Pod other is denied access to api" "NetworkPolicy api-allow exists, Pod other Ready and Service api has ready endpoints" "policy='${policy_name:-not found}', ready='${other_ready:-not found}', api endpoints='${api_endpoints:-0}'"
elif timeout 20 kubectl -n "$APP" exec other -- \
    wget -q -O /dev/null -T 5 "http://$HOST/" >/dev/null 2>&1; then
  fail "Pod other is denied access to api" "connection blocked" "connection succeeded"
else
  pass "Pod other is denied access to api"
fi

# --- intruder (denied) -----------------------------------------------------
intruder_ready=$(kubectl -n "$MON" get pod intruder \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
if [[ -z "$policy_name" || "${api_endpoints:-0}" -lt 1 || "$intruder_ready" != "True" ]]; then
  fail "Pod intruder is denied access to api" "NetworkPolicy api-allow exists, Pod intruder Ready and Service api has ready endpoints" "policy='${policy_name:-not found}', ready='${intruder_ready:-not found}', api endpoints='${api_endpoints:-0}'"
elif timeout 20 kubectl -n "$MON" exec intruder -- \
    wget -q -O /dev/null -T 5 "http://$HOST/" >/dev/null 2>&1; then
  fail "Pod intruder is denied access to api" "connection blocked" "connection succeeded"
else
  pass "Pod intruder is denied access to api"
fi

# --- default-deny policy still in place ------------------------------------
policy_types=$(kubectl -n "$APP" get networkpolicy default-deny \
  -o jsonpath='{.spec.policyTypes[*]}' 2>/dev/null || true)
check_contains "NetworkPolicy default-deny still exists and applies to Ingress" \
  "$policy_types" "Ingress"

summary
