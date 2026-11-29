#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

all_nodes_ready() {
  local nodes
  nodes=$(kubectl get nodes --no-headers 2>/dev/null) || return 1
  [[ -n "$nodes" ]] || return 1
  awk 'NF < 2 || $2 !~ /^Ready/ { failed = 1 } END { exit failed }' <<<"$nodes"
}
check "All nodes are Ready" all_nodes_ready

value=$(kubectl get deployment coredns -n kube-system -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check "CoreDNS has at least 1 ready replica" test "${value:-0}" -ge 1

kube_proxy_all_ready() {
  local statuses
  statuses=$(kubectl get pods -n kube-system -l k8s-app=kube-proxy -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null)
  [[ -n "$statuses" ]] || return 1
  ! grep -qv '^True$' <<<"$statuses"
}

if kubectl get daemonset kube-proxy -n kube-system >/dev/null 2>&1; then
  pod_count=$(kubectl get pods -n kube-system -l k8s-app=kube-proxy --no-headers 2>/dev/null | wc -l | tr -d ' ')
  check "kube-proxy pods exist" test "$pod_count" -gt 0
  check "All kube-proxy pods are Ready" kube_proxy_all_ready
fi

value=$(kubectl get endpoints kube-dns -n kube-system -o jsonpath='{range .subsets[*].addresses[*]}{.ip}{"\n"}{end}' 2>/dev/null || true)
check "kube-dns has at least one endpoint" test -n "$value"

DNS_POD="cka11-dns-check-$$"
trap 'kubectl delete pod "$DNS_POD" --ignore-not-found=true >/dev/null 2>&1 || true' EXIT
kubectl run "$DNS_POD" --image=busybox:1.36 --restart=Never --command -- \
  nslookup kubernetes.default.svc.cluster.local

check "DNS check pod completes successfully" kubectl wait --for=jsonpath='{.status.phase}'=Succeeded "pod/$DNS_POD" --timeout=60s

dns_output=$(kubectl logs "$DNS_POD" 2>/dev/null || true)
check_contains "DNS check pod prints an Address" "$dns_output" "Address"

summary
