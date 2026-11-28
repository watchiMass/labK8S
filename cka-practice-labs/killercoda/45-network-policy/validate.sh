#!/usr/bin/env bash
set -euo pipefail

kubectl get networkpolicy -n backend -o json | python3 -c '
import json, sys
items = json.load(sys.stdin)["items"]
assert len(items) == 1, [i["metadata"]["name"] for i in items]
p = items[0]["spec"]
assert p["podSelector"]["matchLabels"].get("app") == "backend", p["podSelector"]
assert "Ingress" in p.get("policyTypes", []), p.get("policyTypes")
ingress = p.get("ingress", [])
assert ingress, "no ingress rule"
for rule in ingress:
    ports = rule.get("ports", [])
    assert ports, "ingress rule without ports"
    assert all(port.get("protocol") == "TCP" and port.get("port") == 80 for port in ports), ports
    for source in rule.get("from", []):
        assert "ipBlock" not in source, "ipBlock is too permissive for this lab"
assert any(
    any("namespaceSelector" in source and source["namespaceSelector"]["matchLabels"].get("name") == "frontend" for source in rule.get("from", []))
    for rule in ingress
), ingress
'
echo "A single NetworkPolicy, without ipBlock, limited to the frontend namespace on TCP/80."
