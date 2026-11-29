#!/usr/bin/env bash
# Validates the "Traffic isolation" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

APP=cka-t10-app
ADMIN=cka-t10-admin
BLOCKED=cka-t10-blocked
HOST="api.$APP.svc.cluster.local"

info "Validating the connectivity matrix (client and admin allowed, blocked denied)..."

svc_ip=$(kubectl -n "$APP" get service api \
  -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
if [[ -z "$svc_ip" ]]; then
  fail "Service api exists in namespace $APP" "resource exists / setup.sh has been run" "not found"
fi

# --- client ---------------------------------------------------------------
if [[ -n "$svc_ip" ]]; then
  out=$(timeout 20 kubectl -n "$APP" exec client -- nslookup "$HOST" 2>&1 || true)
  check_contains "client resolves $HOST" "$out" "$svc_ip"
fi
body=$(timeout 20 kubectl -n "$APP" exec client -- \
  wget -q -O - -T 5 "http://$HOST/" 2>/dev/null | tr -d '\r\n' || true)
check_contains "client receives 'api' from $HOST over HTTP" "$body" "api"

# --- admin ----------------------------------------------------------------
if [[ -n "$svc_ip" ]]; then
  out=$(timeout 20 kubectl -n "$ADMIN" exec admin -- nslookup "$HOST" 2>&1 || true)
  check_contains "admin resolves $HOST" "$out" "$svc_ip"
fi
body=$(timeout 20 kubectl -n "$ADMIN" exec admin -- \
  wget -q -O - -T 5 "http://$HOST/" 2>/dev/null | tr -d '\r\n' || true)
check_contains "admin receives 'api' from $HOST over HTTP" "$body" "api"

# --- blocked --------------------------------------------------------------
if [[ -n "$svc_ip" ]] && pod_ready "$BLOCKED" blocked; then
  if timeout 20 kubectl -n "$BLOCKED" exec blocked -- \
      wget -q -O - -T 5 "http://$HOST/" >/dev/null 2>&1; then
    fail "blocked Pod is denied access to api" "connection blocked" "connection succeeded"
  else
    pass "blocked Pod is denied access to api"
  fi
else
  fail "blocked Pod is denied access to api" "Service api and a Ready blocked Pod exist so the denial is meaningful" "prerequisite missing"
fi

# --- default-deny policy still in place -----------------------------------
policy_types=$(kubectl -n "$APP" get networkpolicy default-deny \
  -o jsonpath='{.spec.policyTypes[*]}' 2>/dev/null || true)
check_contains "NetworkPolicy default-deny still applies to Ingress" "$policy_types" "Ingress"
check_contains "NetworkPolicy default-deny still applies to Egress" "$policy_types" "Egress"

summary
