#!/usr/bin/env bash
set -euo pipefail

NS=exercise-05

kubectl get networkpolicy backend-policy -n "$NS" -o json | python3 -c '
import json, sys
p = json.load(sys.stdin)["spec"]
assert "Ingress" in p.get("policyTypes", []), p.get("policyTypes")
assert "Egress" in p.get("policyTypes", []), p.get("policyTypes")
assert p["podSelector"]["matchLabels"].get("role") == "backend", p["podSelector"]
ingress = p.get("ingress", [])
assert any(
    any(f.get("podSelector", {}).get("matchLabels", {}).get("role") == "frontend" for f in rule.get("from", []))
    and any(port.get("port") == 80 and port.get("protocol") == "TCP" for port in rule.get("ports", []))
    for rule in ingress
), ingress
egress_ports = {
    (port.get("protocol"), port.get("port"))
    for rule in p.get("egress", [])
    for port in rule.get("ports", [])
}
assert ("UDP", 53) in egress_ports and ("TCP", 53) in egress_ports, egress_ports
'

BACKEND_IP="$(kubectl get pod backend -n "$NS" -o jsonpath='{.status.podIP}')"
kubectl exec frontend -n "$NS" -- wget -qO- -T 3 "http://$BACKEND_IP" >/dev/null

if kubectl exec attacker -n "$NS" -- wget -qO- -T 3 "http://$BACKEND_IP" >/dev/null; then
  echo "FAILED: attacker reached the backend" >&2
  exit 1
fi

echo "NetworkPolicy compliant: ingress frontend:80, egress DNS 53/UDP+TCP, attacker blocked."
