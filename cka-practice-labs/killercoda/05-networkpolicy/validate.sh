#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-05

networkpolicy_ingress_allows_frontend() {
  kubectl get networkpolicy backend-policy -n exercise-05 -o json 2>/dev/null | python3 -c '
import json, sys
p = json.load(sys.stdin)["spec"]
ok = any(
    any(f.get("podSelector", {}).get("matchLabels", {}).get("role") == "frontend" for f in rule.get("from", []))
    and any(port.get("port") == 80 and port.get("protocol") == "TCP" for port in rule.get("ports", []))
    for rule in p.get("ingress", [])
)
sys.exit(0 if ok else 1)
'
}

value=$(kubectl get networkpolicy backend-policy -n "$NS" -o jsonpath='{range .spec.policyTypes[*]}{.}{"\n"}{end}' 2>/dev/null || true)
check_contains "NetworkPolicy backend-policy includes the Ingress policy type" "$value" "Ingress"
check_contains "NetworkPolicy backend-policy includes the Egress policy type" "$value" "Egress"

value=$(kubectl get networkpolicy backend-policy -n "$NS" -o jsonpath='{.spec.podSelector.matchLabels.role}' 2>/dev/null || true)
check_eq "NetworkPolicy backend-policy selects pods with role=backend" "$value" "backend"

check "NetworkPolicy ingress allows TCP port 80 from frontend pods" networkpolicy_ingress_allows_frontend

value=$(kubectl get networkpolicy backend-policy -n "$NS" -o jsonpath='{range .spec.egress[*].ports[*]}{.protocol}/{.port}{"\n"}{end}' 2>/dev/null || true)
matched=$(grep -Fx -m1 'UDP/53' <<<"$value" || true)
check_eq "NetworkPolicy egress allows DNS on UDP port 53" "$matched" "UDP/53"

matched=$(grep -Fx -m1 'TCP/53' <<<"$value" || true)
check_eq "NetworkPolicy egress allows DNS on TCP port 53" "$matched" "TCP/53"

BACKEND_IP=$(kubectl get pod backend -n "$NS" -o jsonpath='{.status.podIP}' 2>/dev/null || true)
check "Frontend can reach the backend on its pod IP" bash -c "[[ -n \"$BACKEND_IP\" ]] && kubectl exec frontend -n exercise-05 -- wget -qO- -T 3 http://$BACKEND_IP >/dev/null 2>&1"
attacker_blocked() {
  kubectl get pod attacker -n exercise-05 >/dev/null 2>&1 || return 1
  [[ "$(kubectl get pod attacker -n exercise-05 -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]] || return 1
  [[ -n "$BACKEND_IP" ]] || return 1
  ! kubectl exec attacker -n exercise-05 -- wget -qO- -T 3 "http://$BACKEND_IP" >/dev/null 2>&1
}
check "Attacker cannot reach the backend" attacker_blocked

summary
