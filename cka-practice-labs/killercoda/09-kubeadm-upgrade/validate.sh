#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

node_total=$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')
check "Cluster has at least one node" test "$node_total" -gt 0

versions=$(kubectl get nodes -o jsonpath='{range .items[*]}{.status.nodeInfo.kubeletVersion}{"\n"}{end}' 2>/dev/null || true)
unique_versions=$(printf '%s\n' "$versions" | sed '/^$/d' | sort -u | wc -l | tr -d ' ')
check_eq "All nodes use the same kubelet version" "$unique_versions" "1"

statuses=$(kubectl get nodes -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null || true)
ready_count=$(grep -cx 'True' <<<"$statuses" || true)
check "All nodes are Ready" bash -c "[[ $node_total -gt 0 && $ready_count -eq $node_total ]]"

check "kubeadm is available" kubeadm version
check "kubelet is available" kubelet --version
check "kubectl client is available" kubectl version --client

summary
