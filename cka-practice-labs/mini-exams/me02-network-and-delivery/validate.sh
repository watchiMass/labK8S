#!/usr/bin/env bash
# Validates the five tasks of the "Network and delivery" mini-exam.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout
ensure_helm

NS_ING=cka-me02-ingress
NS_NET=cka-me02-netpol
NS_GW=cka-me02-gw
NS_HELM=cka-me02-helm
NS_RBAC=cka-me02-rbac
NODEPORT_FILE="$SCRIPT_DIR/nodeport.txt"
NODEIP_FILE="$SCRIPT_DIR/nodeip.txt"
SCORE=0

award_eq() {
  local pts="$1" desc="$2" got="${3:-}" want="${4:-}"
  if [[ "$got" == "$want" ]]; then
    pass "$desc"
    SCORE=$((SCORE + pts))
  else
    fail "$desc" "$want" "${got:-<empty>}"
  fi
}

award_contains() {
  local pts="$1" desc="$2" haystack="${3:-}" needle="$4"
  if [[ "$haystack" == *"$needle"* ]]; then
    pass "$desc"
    SCORE=$((SCORE + pts))
  else
    fail "$desc" "contains '$needle'" "${haystack:-<empty>}"
  fi
}

node_port=$(cat "$NODEPORT_FILE" 2>/dev/null || true)
node_ip=$(cat "$NODEIP_FILE" 2>/dev/null || true)

# ---------------------------------------------------------------------------
# Task 1 - Ingress path routing (20 points)
# ---------------------------------------------------------------------------
info "Task 1/5 - Ingress path routing (20 points)"
hosts=$(kubectl -n "$NS_ING" get ingress apps \
  -o jsonpath='{range .spec.rules[*]}{.host}{"\n"}{end}' 2>/dev/null || true)
a_backend=$(kubectl -n "$NS_ING" get ingress apps \
  -o jsonpath='{.spec.rules[*].http.paths[?(@.path=="/a")].backend.service.name}' 2>/dev/null || true)
b_backend=$(kubectl -n "$NS_ING" get ingress apps \
  -o jsonpath='{.spec.rules[*].http.paths[?(@.path=="/b")].backend.service.name}' 2>/dev/null || true)

award_contains 4 "Ingress apps declares Host apps.example.com" "$hosts" "apps.example.com"
award_eq 4 "Ingress /a routes to Service app-a" "$a_backend" "app-a"
award_eq 4 "Ingress /b routes to Service app-b" "$b_backend" "app-b"

if [[ -n "$node_port" && -n "$node_ip" ]]; then
  body_a=$(timeout 20 kubectl -n "$NS_ING" exec client -- \
    curl -fsS --max-time 5 -H 'Host: apps.example.com' \
    "http://$node_ip:$node_port/a" 2>/dev/null | tr -d '\r\n' || true)
  award_contains 4 "client gets app-a through the Ingress" "$body_a" "app-a"

  body_b=$(timeout 20 kubectl -n "$NS_ING" exec client -- \
    curl -fsS --max-time 5 -H 'Host: apps.example.com' \
    "http://$node_ip:$node_port/b" 2>/dev/null | tr -d '\r\n' || true)
  award_contains 4 "client gets app-b through the Ingress" "$body_b" "app-b"
else
  fail "NodePort and node IP are available for the app-a Ingress check" "nodeport.txt and nodeip.txt exist / setup.sh has been run" "not found"
  fail "NodePort and node IP are available for the app-b Ingress check" "nodeport.txt and nodeip.txt exist / setup.sh has been run" "not found"
fi

# ---------------------------------------------------------------------------
# Task 2 - NetworkPolicy (25 points)
# ---------------------------------------------------------------------------
info "Task 2/5 - NetworkPolicy (25 points)"
np=$(kubectl -n "$NS_NET" get networkpolicy api-allow \
  -o jsonpath='{.metadata.name}' 2>/dev/null || true)
award_eq 5 "NetworkPolicy api-allow exists in $NS_NET" "$np" "api-allow"

body=$(timeout 20 kubectl -n "$NS_NET" exec allowed -- \
  wget -q -O - -T 5 "http://api.$NS_NET.svc.cluster.local/" 2>/dev/null \
  | tr -d '\r\n' || true)
award_contains 10 "allowed Pod receives 'api'" "$body" "api"

denied_ready=$(kubectl -n "$NS_NET" get pod denied \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
api_endpoints=$(endpoint_count "$NS_NET" api)
if [[ -z "$np" || "$denied_ready" != "True" || "${api_endpoints:-0}" -lt 1 ]]; then
  fail "denied Pod is blocked from api" "NetworkPolicy api-allow exists, Pod denied Ready and Service api has ready endpoints" "policy='${np:-not found}', ready='${denied_ready:-not found}', api endpoints='${api_endpoints:-0}'"
elif timeout 20 kubectl -n "$NS_NET" exec denied -- \
    wget -q -O /dev/null -T 4 "http://api.$NS_NET.svc.cluster.local/" >/dev/null 2>&1; then
  fail "denied Pod is blocked from api" "connection blocked" "connection succeeded"
else
  pass "denied Pod is blocked from api"
  SCORE=$((SCORE + 10))
fi

types=$(kubectl -n "$NS_NET" get networkpolicy default-deny \
  -o jsonpath='{.spec.policyTypes[*]}' 2>/dev/null || true)
award_contains 0 "default-deny still applies to Ingress" "$types" "Ingress"

# ---------------------------------------------------------------------------
# Task 3 - Gateway API (20 points)
# ---------------------------------------------------------------------------
info "Task 3/5 - Gateway API (20 points)"
route=$(kubectl -n "$NS_GW" get httproute split \
  -o jsonpath='{.metadata.name}' 2>/dev/null || true)
award_eq 5 "HTTPRoute split exists in $NS_GW" "$route" "split"

parents=$(kubectl -n "$NS_GW" get httproute split \
  -o jsonpath='{range .spec.parentRefs[*]}{.name}{":"}{.sectionName}{" "}{end}' 2>/dev/null || true)
award_contains 5 "HTTPRoute attaches to Gateway edge (listener http)" "$parents" "edge:http"

hostnames=$(kubectl -n "$NS_GW" get httproute split \
  -o jsonpath='{.spec.hostnames[*]}' 2>/dev/null || true)
award_contains 5 "HTTPRoute matches app.example.com" "$hostnames" "app.example.com"

rule_dump=$(kubectl -n "$NS_GW" get httproute split \
  -o jsonpath='{range .spec.rules[*]}{.matches[0].path.value}{"|"}{range .backendRefs[*]}{.name}{":"}{.port}{":"}{.weight}{","}{end}{"\n"}{end}' 2>/dev/null || true)
rules_ok=1
[[ "$rule_dump" == *"/canary|"* ]] || rules_ok=0
[[ "$rule_dump" == *"canary:80:100"* ]] || rules_ok=0
[[ "$rule_dump" == *"stable:80:90"* ]] || rules_ok=0
[[ "$rule_dump" == *"canary:80:10"* ]] || rules_ok=0
if [[ "$rules_ok" -eq 1 ]]; then
  pass "HTTPRoute has the /canary and weighted / rules"
  SCORE=$((SCORE + 5))
else
  fail "HTTPRoute has the /canary and weighted / rules" "rules include canary:80:100, stable:80:90 and canary:80:10" "${rule_dump:-<empty>}"
fi

# ---------------------------------------------------------------------------
# Task 4 - Helm release (15 points)
# ---------------------------------------------------------------------------
info "Task 4/5 - Helm release (15 points)"
status_out=$(helm -n "$NS_HELM" status storefront 2>/dev/null || true)
status=$(printf '%s\n' "$status_out" | awk '/^STATUS:/ {print $2; exit}')
award_eq 5 "Helm release storefront is deployed" "$status" "deployed"

revision=$(printf '%s\n' "$status_out" | awk '/^REVISION:/ {print $2; exit}')
award_eq 5 "Helm release is at revision 3 after rollback" "$revision" "3"

if kubectl -n "$NS_HELM" get deployment storefront >/dev/null 2>&1; then
  wait_deployment "$NS_HELM" storefront 120 || true
fi
ready=$(kubectl -n "$NS_HELM" get deployment storefront \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
spec=$(kubectl -n "$NS_HELM" get deployment storefront \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
if [[ "$spec" == "2" && "$ready" == "2" ]]; then
  pass "Deployment storefront is 2/2 Ready"
  SCORE=$((SCORE + 5))
else
  fail "Deployment storefront is 2/2 Ready" "2/2 Ready" "spec '${spec:-0}', ready '${ready:-0}'"
fi

# ---------------------------------------------------------------------------
# Task 5 - RBAC (20 points)
# ---------------------------------------------------------------------------
info "Task 5/5 - RBAC (20 points)"
SA_USER="system:serviceaccount:$NS_RBAC:metrics-reader"
role=$(kubectl -n "$NS_RBAC" get role cm-reader \
  -o jsonpath='{.metadata.name}' 2>/dev/null || true)
award_eq 5 "Role cm-reader exists in $NS_RBAC" "$role" "cm-reader"

subject=$(kubectl -n "$NS_RBAC" get rolebinding metrics-binding \
  -o jsonpath='{.subjects[?(@.name=="metrics-reader")].kind}' 2>/dev/null || true)
award_eq 5 "RoleBinding metrics-binding binds ServiceAccount metrics-reader" "$subject" "ServiceAccount"

can_cm=$(kubectl auth can-i get configmaps --as="$SA_USER" -n "$NS_RBAC" 2>/dev/null || true)
award_eq 5 "metrics-reader can get ConfigMaps in $NS_RBAC" "$can_cm" "yes"

sa_user_exists=$(kubectl -n "$NS_RBAC" get serviceaccount metrics-reader -o name 2>/dev/null || true)
if [[ -n "$sa_user_exists" ]]; then
  can_secret=$(kubectl auth can-i get secrets --as="$SA_USER" -n "$NS_RBAC" 2>/dev/null || true)
  award_eq 5 "metrics-reader cannot get Secrets in $NS_RBAC" "$can_secret" "no"
else
  fail "metrics-reader cannot get Secrets in $NS_RBAC" "ServiceAccount metrics-reader exists and cannot get Secrets" "ServiceAccount not found"
fi

# ---------------------------------------------------------------------------
# Score
# ---------------------------------------------------------------------------
echo
echo "Score: $SCORE/100"
summary
