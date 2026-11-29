#!/usr/bin/env bash
# Validates the "Egress policy" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

CLIENT_NS=cka-n06
TARGET_NS=cka-n06-target
HOST="api.$TARGET_NS.svc.cluster.local"

info "Validating the egress allow-list of Pod client..."

svc_ip=$(kubectl -n "$TARGET_NS" get service api \
  -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
if [[ -z "$svc_ip" ]]; then
  fail "Service api exists in namespace $TARGET_NS" "resource exists / setup.sh has been run" "not found"
fi

# --- DNS resolution --------------------------------------------------------
if [[ -n "$svc_ip" ]]; then
  out=$(kubectl -n "$CLIENT_NS" exec client -- nslookup "$HOST" 2>&1 || true)
  check_contains "Pod client resolves $HOST to $svc_ip" "$out" "$svc_ip"
fi

# --- HTTP to api by name (namespace/pod selector rule) ---------------------
body=$(kubectl -n "$CLIENT_NS" exec client -- \
  wget -q -O - -T 5 "http://$HOST/" 2>/dev/null | tr -d '\r\n' || true)
check_contains "Pod client receives 'api' from $HOST" "$body" "api"

# --- External IP allow-list ------------------------------------------------
# Use nc (not wget) so the HTTP redirect is not followed and the response
# status line proves that TCP/80 was allowed. The 5-second nc timeout bounds
# the blocked path; do not wrap the exec in an outer timeout.
http_probe() {
  local ip="$1"
  kubectl -n "$CLIENT_NS" exec client -- sh -c \
    "printf 'GET / HTTP/1.0\r\nHost: $ip\r\n\r\n' | nc -w 5 $ip 80" 2>/dev/null || true
}

allowed_out=$(http_probe 1.1.1.1)
check_contains "Pod client reaches 1.1.1.1 on TCP/80 (HTTP response)" "$allowed_out" "HTTP/"

client_ready=$(kubectl -n "$CLIENT_NS" get pod client \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
egress_policy=$(kubectl -n "$CLIENT_NS" get networkpolicy default-deny-egress -o name 2>/dev/null || true)
if [[ -z "$egress_policy" || "$client_ready" != "True" ]]; then
  fail "Pod client is denied access to 1.0.0.1:80" "NetworkPolicy default-deny-egress exists and Pod client Ready" "policy='${egress_policy:-not found}', ready='${client_ready:-not found}'"
else
  blocked_out=$(http_probe 1.0.0.1)
  if [[ "$blocked_out" == *"HTTP/"* ]]; then
    fail "Pod client is denied access to 1.0.0.1:80" "connection blocked" "connection succeeded"
  else
    pass "Pod client is denied access to 1.0.0.1:80"
  fi
fi

# --- default-deny policy still in place ------------------------------------
policy_types=$(kubectl -n "$CLIENT_NS" get networkpolicy default-deny-egress \
  -o jsonpath='{.spec.policyTypes[*]}' 2>/dev/null || true)
check_contains "NetworkPolicy default-deny-egress still exists and applies to Egress" \
  "$policy_types" "Egress"

summary
