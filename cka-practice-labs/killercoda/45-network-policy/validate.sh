#!/usr/bin/env bash
# Validates the "Network Policy" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=backend

policy_count=$(kubectl -n "$NS" get networkpolicy \
  -o jsonpath='{.items[*].metadata.name}' 2>/dev/null | wc -w | tr -d ' ')
check_eq "Exactly one NetworkPolicy exists in namespace backend" "$policy_count" "1"

policy=$(kubectl -n "$NS" get networkpolicy \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)

policy_json() {
  kubectl -n "$NS" get networkpolicy "$policy" -o json 2>/dev/null
}

check_eq "NetworkPolicy selects pods with app=backend" \
  "$(kubectl -n "$NS" get networkpolicy "$policy" \
    -o jsonpath='{.spec.podSelector.matchLabels.app}' 2>/dev/null || true)" \
  "backend"

policy_types=$(kubectl -n "$NS" get networkpolicy "$policy" \
  -o jsonpath='{.spec.policyTypes[*]}' 2>/dev/null || true)
check_contains "NetworkPolicy applies to Ingress traffic" "$policy_types" "Ingress"

ingress_ports_valid() {
  policy_json | python3 -c '
import json, sys
p = json.load(sys.stdin)["spec"]
ingress = p.get("ingress", [])
assert ingress, "no ingress rule"
for rule in ingress:
    ports = rule.get("ports", [])
    assert ports, "ingress rule without ports"
    assert all(
        port.get("protocol") == "TCP" and port.get("port") == 80
        for port in ports
    ), ports
'
}

no_ipblock() {
  [[ -n "$policy" ]] || return 1
  policy_json | python3 -c '
import json, sys
ingress = json.load(sys.stdin)["spec"].get("ingress", [])
assert ingress, "no ingress rule"
for rule in ingress:
    for source in rule.get("from", []):
        assert "ipBlock" not in source, "ipBlock is too permissive for this lab"
'
}

allows_frontend_namespace() {
  policy_json | python3 -c '
import json, sys
ingress = json.load(sys.stdin)["spec"].get("ingress", [])
assert any(
    any(
        "namespaceSelector" in source
        and source["namespaceSelector"].get("matchLabels", {}).get("name") == "frontend"
        for source in rule.get("from", [])
    )
    for rule in ingress
), ingress
'
}

check "Every ingress rule allows only TCP port 80" ingress_ports_valid
check "NetworkPolicy does not use an ipBlock source" no_ipblock
check "NetworkPolicy allows traffic from the frontend namespace" allows_frontend_namespace

summary
