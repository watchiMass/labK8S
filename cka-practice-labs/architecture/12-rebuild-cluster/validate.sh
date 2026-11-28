#!/usr/bin/env bash
# Validates the "Rebuild the cluster from scratch" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

NS=cka-a12

check_deployment_ready() {
  local ns="$1" name="$2" label="$3" want ready
  want="$(kubectl -n "$ns" get deployment "$name" \
    -o jsonpath='{.spec.replicas}' 2>/dev/null || true)"
  ready="$(kubectl -n "$ns" get deployment "$name" \
    -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)"
  if [[ -n "$want" && "$want" -gt 0 && "$ready" == "$want" ]]; then
    pass "$label is Ready ($ready/$want)"
  else
    fail "$label is not Ready (got '${ready:-none}/${want:-none}', want all replicas Ready)"
  fi
}

check_daemonset_ready() {
  local ns="$1" name="$2" label="$3" want ready
  want="$(kubectl -n "$ns" get daemonset "$name" \
    -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || true)"
  ready="$(kubectl -n "$ns" get daemonset "$name" \
    -o jsonpath='{.status.numberReady}' 2>/dev/null || true)"
  if [[ -n "$want" && "$want" -gt 0 && "$ready" == "$want" ]]; then
    pass "$label DaemonSet is Ready ($ready/$want)"
  else
    fail "$label DaemonSet is not Ready (got '${ready:-none}/${want:-none}', want all scheduled pods Ready)"
  fi
}

if ! command -v kubectl >/dev/null 2>&1; then
  fail "kubectl is not installed or not in PATH."
  summary
fi

if ! kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1; then
  fail "Kubernetes API is not reachable with the current kubeconfig. Copy /etc/kubernetes/admin.conf to \$HOME/.kube/config after rebuilding."
  summary
fi

readyz="$(kubectl get --raw=/readyz --request-timeout=5s 2>/dev/null || true)"
check_contains "The Kubernetes API reports ready" "$readyz" "ok"

nodes="$(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | sed '/^$/d')"
if [[ -z "$nodes" ]]; then
  fail "No nodes are registered in the cluster."
  summary
fi

node_count="$(printf '%s\n' "$nodes" | wc -l | tr -d ' ')"
check_eq "Exactly 3 nodes are registered" "$node_count" "3"

while IFS= read -r node; do
  [[ -n "$node" ]] || continue
  ready="$(kubectl get node "$node" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)"
  check_eq "Node $node is Ready" "$ready" "True"
done <<< "$nodes"

info "Validating kube-system components..."
check_deployment_ready kube-system coredns "CoreDNS"
check_daemonset_ready kube-system cilium "Cilium"
check_daemonset_ready kube-system kube-proxy "kube-proxy"

info "Validating the cka-a12 test workload..."
wait_deployment "$NS" smoke 30 || true
smoke_want="$(kubectl -n "$NS" get deployment smoke \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)"
smoke_ready="$(kubectl -n "$NS" get deployment smoke \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)"
check_eq "Deployment cka-a12/smoke has 1 replica" "$smoke_want" "1"
check_eq "Deployment cka-a12/smoke is Ready" "$smoke_ready" "1"

dns_output="$(kubectl -n "$NS" exec deployment/smoke -- \
  nslookup kubernetes.default.svc.cluster.local 2>/dev/null)"
dns_rc=$?
if [[ "$dns_rc" -eq 0 && "$dns_output" == *"kubernetes.default.svc.cluster.local"* ]]; then
  pass "DNS resolution works from Deployment cka-a12/smoke"
else
  fail "DNS resolution from Deployment cka-a12/smoke failed (exit code $dns_rc)"
fi

summary
