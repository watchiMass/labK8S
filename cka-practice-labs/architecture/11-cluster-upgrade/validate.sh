#!/usr/bin/env bash
# Validates the "Cluster upgrade" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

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
  fail "Kubernetes API is not reachable with the current kubeconfig."
  summary
fi
pass "Kubernetes API is reachable"

nodes="$(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | sed '/^$/d')"
if [[ -z "$nodes" ]]; then
  fail "No nodes are registered in the cluster."
  summary
fi

info "Validating kubelet versions and node readiness..."
while IFS= read -r node; do
  [[ -n "$node" ]] || continue
  version="$(kubectl get node "$node" \
    -o jsonpath='{.status.nodeInfo.kubeletVersion}' 2>/dev/null || true)"
  check_eq "Node $node runs kubelet v1.37.0" "$version" "v1.37.0"
done <<< "$nodes"

while IFS= read -r node; do
  [[ -n "$node" ]] || continue
  ready="$(kubectl get node "$node" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)"
  check_eq "Node $node is Ready" "$ready" "True"

  unschedulable="$(kubectl get node "$node" \
    -o jsonpath='{.spec.unschedulable}' 2>/dev/null || true)"
  if [[ "$unschedulable" == "true" ]]; then
    fail "Node $node is still cordoned (unschedulable)"
  else
    pass "Node $node is schedulable"
  fi
done <<< "$nodes"

kubeadm_version="$(kubeadm version -o short 2>/dev/null || true)"
check_eq "kubeadm binary is v1.37.0" "$kubeadm_version" "v1.37.0"

info "Validating cluster components..."
check_deployment_ready kube-system coredns "CoreDNS"
check_daemonset_ready kube-system cilium "Cilium"
check_daemonset_ready kube-system kube-proxy "kube-proxy"

summary
