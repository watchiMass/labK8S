#!/usr/bin/env bash
set -euo pipefail

kubectl get nodes --no-headers | awk 'NF < 2 || $2 !~ /^Ready/ { failed = 1 } END { exit failed }'

kubectl get deployment coredns -n kube-system -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d.get("status", {}).get("readyReplicas", 0) >= 1, d.get("status", {})
'

if kubectl get daemonset kube-proxy -n kube-system >/dev/null 2>&1; then
  kubectl get pods -n kube-system -l k8s-app=kube-proxy -o json | python3 -c '
import json, sys
pods = json.load(sys.stdin)["items"]
assert pods, "no kube-proxy pods"
assert all(
    any(c["type"] == "Ready" and c["status"] == "True" for c in p["status"].get("conditions", []))
    for p in pods
), "at least one kube-proxy pod is not Ready"
'
fi

kubectl get endpoints kube-dns -n kube-system -o json | python3 -c '
import json, sys
e = json.load(sys.stdin)
addresses = [a for s in e.get("subsets", []) for a in s.get("addresses", [])]
assert addresses, "kube-dns has no endpoints"
'

DNS_POD="cka11-dns-check-$$"
trap 'kubectl delete pod "$DNS_POD" --ignore-not-found=true >/dev/null 2>&1 || true' EXIT
kubectl run "$DNS_POD" --image=busybox:1.36 --restart=Never --command -- \
  nslookup kubernetes.default.svc.cluster.local
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded "pod/$DNS_POD" --timeout=60s
kubectl logs "$DNS_POD" | grep -q 'Address'
echo "Nodes Ready, CoreDNS/kube-proxy available and DNS resolution working."
