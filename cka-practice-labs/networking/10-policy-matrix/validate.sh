#!/usr/bin/env bash
# Validates the "Policy matrix" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

FRONT=cka-n10-front
API=cka-n10-api
DB=cka-n10-db
OPS=cka-n10-ops

HOST_API="api.$API.svc.cluster.local"
HOST_DB="db.$DB.svc.cluster.local:5432"

info "Validating the approved access matrix..."

http_body() {
  local ns="$1" pod="$2" url="$3"
  timeout 20 kubectl -n "$ns" exec "$pod" -- \
    wget -q -O - -T 5 "$url" 2>/dev/null | tr -d '\r\n' || true
}

denied() {
  local ns="$1" pod="$2" url="$3"
  ! timeout 20 kubectl -n "$ns" exec "$pod" -- \
    wget -q -O - -T 5 "$url" >/dev/null 2>&1
}

# --- allowed paths ---------------------------------------------------------
body=$(http_body "$FRONT" front "http://$HOST_API/")
check_contains "front reaches api over HTTP" "$body" "api"

body=$(http_body "$API" api-client "http://$HOST_DB/")
check_contains "api-client reaches db over HTTP" "$body" "db"

body=$(http_body "$OPS" ops "http://$HOST_API/")
check_contains "ops reaches api over HTTP" "$body" "api"

body=$(http_body "$OPS" ops "http://$HOST_DB/")
check_contains "ops reaches db over HTTP" "$body" "db"

# --- denied paths ----------------------------------------------------------
if denied "$FRONT" front "http://$HOST_DB/"; then
  pass "front is denied access to db"
else
  fail "front can reach db but must stay denied"
fi

if denied "$DB" db-client "http://$HOST_API/"; then
  pass "db-client is denied access to api"
else
  fail "db-client can reach api but must stay denied"
fi

# --- cluster DNS from every client ----------------------------------------
kube_ip=$(kubectl get service kubernetes -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
if [[ -z "$kube_ip" ]]; then
  fail "Could not read the ClusterIP of Service kubernetes"
else
  for pair in "$FRONT:front" "$API:api-client" "$DB:db-client" "$OPS:ops"; do
    ns="${pair%%:*}"
    pod="${pair##*:}"
    out=$(timeout 20 kubectl -n "$ns" exec "$pod" -- \
      nslookup kubernetes.default.svc.cluster.local 2>&1 || true)
    check_contains "$pod ($ns) resolves cluster DNS names" "$out" "$kube_ip"
  done
fi

# --- default-deny policies must remain ------------------------------------
for ns in "$FRONT" "$API" "$DB" "$OPS"; do
  types=$(kubectl -n "$ns" get networkpolicy default-deny \
    -o jsonpath='{.spec.policyTypes[*]}' 2>/dev/null || true)
  if [[ -z "$types" ]]; then
    fail "NetworkPolicy default-deny is missing in namespace $ns"
  else
    check_contains "$ns/default-deny still applies to Ingress" "$types" "Ingress"
    check_contains "$ns/default-deny still applies to Egress" "$types" "Egress"
  fi
done

summary
