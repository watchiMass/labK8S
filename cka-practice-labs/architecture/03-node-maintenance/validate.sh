#!/usr/bin/env bash
# Validates the "Worker node maintenance" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a03

NODE=""
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  NODE=$(cat "$SCRIPT_DIR/node.txt")
fi
if [[ -z "$NODE" ]]; then
  fail "node.txt exists" "resource exists / setup.sh has been run" "not found"
  summary
fi

info "Validating the maintenance state of worker $NODE..."

unschedulable=$(kubectl get node "$NODE" \
  -o jsonpath='{.spec.unschedulable}' 2>/dev/null || true)
check_eq "Node $NODE is cordoned (unschedulable=true)" "$unschedulable" "true"

node_present=0
if kubectl get node "$NODE" >/dev/null 2>&1; then
  node_present=1
fi
web_ready=$(kubectl -n "$NS" get deployment web \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)

if [[ "$node_present" -eq 1 && "${web_ready:-0}" -ge 4 ]]; then
  pods_on_node=$(kubectl -n "$NS" get pods \
    --field-selector "spec.nodeName=$NODE" --no-headers 2>/dev/null \
    | wc -l | tr -d ' ')
  check_eq "No $NS Pods remain on $NODE" "$pods_on_node" "0"
else
  fail "No $NS Pods remain on $NODE" "Node $NODE exists and Deployment web has 4 ready replicas so the drain result is meaningful" "node present=${node_present}, readyReplicas=${web_ready:-0}"
fi

if [[ "$node_present" -eq 1 && "${web_ready:-0}" -ge 4 ]]; then
  web_on_node=$(kubectl -n "$NS" get pods -l app=web \
    --field-selector "spec.nodeName=$NODE" --no-headers 2>/dev/null \
    | wc -l | tr -d ' ')
  check_eq "No web Pods run on $NODE" "$web_on_node" "0"
else
  fail "No web Pods run on $NODE" "Node $NODE exists and Deployment web has 4 ready replicas so the drain result is meaningful" "node present=${node_present}, readyReplicas=${web_ready:-0}"
fi

replicas=$(kubectl -n "$NS" get deployment web \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment web still requests 4 replicas" "$replicas" "4"

ready_replicas=$(kubectl -n "$NS" get deployment web \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment web still has 4 ready replicas" "$ready_replicas" "4"

image=$(kubectl -n "$NS" get deployment web \
  -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
check_eq "Deployment web still runs nginx:1.27-alpine" "$image" "nginx:1.27-alpine"

other_nodes_pods=$(kubectl -n "$NS" get pods -l app=web \
  -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' 2>/dev/null \
  | awk -v n="$NODE" 'NF && $0 != n {count++} END {print count + 0}')
check_eq "All web Pods run on other nodes" "$other_nodes_pods" "4"

summary
