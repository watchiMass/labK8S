#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-15

httproute_rule_ok() {
  kubectl get httproute web-route -n exercise-15 -o json 2>/dev/null | python3 -c '
import json, sys
r = json.load(sys.stdin)
ok = any(
    any(m.get("path", {}).get("type") == "PathPrefix" and m.get("path", {}).get("value") == "/" for m in rule.get("matches", []))
    and any(b.get("name") == "web-svc" and b.get("port") == 80 for b in rule.get("backendRefs", []))
    for rule in r["spec"].get("rules", [])
)
sys.exit(0 if ok else 1)
'
}

value=$(kubectl get gateway web-gateway -n "$NS" -o jsonpath='{.spec.gatewayClassName}' 2>/dev/null || true)
check "Gateway web-gateway has a gatewayClassName" test -n "$value"

listeners=$(kubectl get gateway web-gateway -n "$NS" -o jsonpath='{range .spec.listeners[*]}{.port}/{.protocol}{"\n"}{end}' 2>/dev/null || true)
matched=$(grep -Fx -m1 '80/HTTP' <<<"$listeners" || true)
check_eq "Gateway web-gateway has an HTTP listener on port 80" "$matched" "80/HTTP"

parent_names=$(kubectl get httproute web-route -n "$NS" -o jsonpath='{range .spec.parentRefs[*]}{.name}{"\n"}{end}' 2>/dev/null || true)
matched=$(grep -Fx -m1 'web-gateway' <<<"$parent_names" || true)
check_eq "HTTPRoute web-route references web-gateway as a parent" "$matched" "web-gateway"

check "HTTPRoute web-route matches PathPrefix / and routes to web-svc:80" httproute_rule_ok

value=$(kubectl get deployment web -n "$NS" -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment web has 2 replicas" "$value" "2"

value=$(kubectl get deployment web -n "$NS" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment web has 2 ready replicas" "$value" "2"

ports=$(kubectl get service web-svc -n "$NS" -o jsonpath='{range .spec.ports[*]}{.port}{"\n"}{end}' 2>/dev/null || true)
matched=$(grep -Fx -m1 '80' <<<"$ports" || true)
check_eq "Service web-svc exposes port 80" "$matched" "80"

summary
