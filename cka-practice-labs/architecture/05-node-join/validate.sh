#!/usr/bin/env bash
# Validates the "Rejoin a worker node" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a05
NODE_FILE="$SCRIPT_DIR/node.txt"

if [[ ! -s "$NODE_FILE" ]]; then
  fail "node.txt present and non-empty" "resource exists / setup.sh has been run" "not found or empty"
  summary
fi

NODE="$(head -n1 "$NODE_FILE")"
info "Validating the state of node $NODE and of DaemonSet $NS/node-agent..."

node_ready=$(kubectl get node "$NODE" \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "Node $NODE is registered and Ready" "$node_ready" "True"

kubelet_state=$(ssh -o BatchMode=yes -o ConnectTimeout=5 "$NODE" \
  systemctl is-active kubelet 2>/dev/null || true)
check_eq "kubelet is active on $NODE" "$kubelet_state" "active"

# Give the DaemonSet controller a short window to create the pod after the join.
running_on_node=0
for _ in $(seq 1 60); do
  running_on_node=$(kubectl -n "$NS" get pods -l app=node-agent \
    -o jsonpath='{range .items[*]}{.spec.nodeName}{" "}{.status.phase}{"\n"}{end}' 2>/dev/null \
    | awk -v n="$NODE" '$1 == n && $2 == "Running" {count++} END {print count + 0}')
  [[ "$running_on_node" -ge 1 ]] && break
  sleep 2
done

if [[ "$running_on_node" -ge 1 ]]; then
  pass "DaemonSet node-agent has $running_on_node Running Pod(s) on $NODE"
else
  fail "DaemonSet node-agent has a Running Pod on $NODE" "at least 1 Running Pod" "0 Running Pods"
fi

summary
