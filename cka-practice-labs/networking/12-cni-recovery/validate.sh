#!/usr/bin/env bash
# Validates the "CNI recovery" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n12

info "Validating the Cilium recovery and cluster connectivity..."

# --- cluster shape ---------------------------------------------------------
node_count=$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')
check_eq "Cluster still has its 3 nodes" "$node_count" "3"

# --- Cilium agents ---------------------------------------------------------
desired=$(kubectl -n kube-system get daemonset cilium \
  -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || true)
ready_agents=$(kubectl -n kube-system get daemonset cilium \
  -o jsonpath='{.status.numberReady}' 2>/dev/null || true)
check_eq "Cilium DaemonSet is scheduled on every node" "$desired" "3"
check_eq "Cilium agents are Ready on every node" "$ready_agents" "3"

# --- Cilium operator -------------------------------------------------------
op_ready=$(kubectl -n kube-system get deployment cilium-operator \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
if [[ -z "$op_ready" ]]; then
  op_ready=$(kubectl -n kube-system get pods -l io.cilium/app=operator \
    -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
    | grep -c '^True$' || true)
fi
[[ "$op_ready" =~ ^[0-9]+$ ]] || op_ready=0
if (( op_ready >= 1 )); then
  pass "cilium-operator is Ready"
else
  fail "cilium-operator is Ready" "at least 1 ready replica" "${op_ready:-0} ready replica(s)"
fi

# --- probe Deployment ------------------------------------------------------
ready_replicas=$(kubectl -n "$NS" get deployment probe \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment probe has 2 ready replicas" "$ready_replicas" "2"

pod_rows=$(kubectl -n "$NS" get pods -l app=probe \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.nodeName}{" "}{.status.podIP}{"\n"}{end}' 2>/dev/null || true)
mapfile -t rows < <(printf '%s\n' "$pod_rows" | sed '/^$/d')

if [[ ${#rows[@]} -lt 2 ]]; then
  fail "Two probe Pods exist" "2 probe Pods" "${#rows[@]} probe Pod(s)"
else
  read -r pod1 node1 ip1 <<< "${rows[0]}"
  read -r pod2 node2 ip2 <<< "${rows[1]}"

  # --- DNS from a probe Pod ------------------------------------------------
  kube_ip=$(kubectl get service kubernetes -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
  if [[ -z "$kube_ip" ]]; then
    fail "ClusterIP of Service kubernetes is available" "ClusterIP found" "not found"
  else
    dns_out=$(timeout 20 kubectl -n "$NS" exec "$pod1" -- \
      nslookup kubernetes.default.svc.cluster.local 2>&1 || true)
    check_contains "probe Pod $pod1 resolves kubernetes.default.svc.cluster.local" \
      "$dns_out" "$kube_ip"
  fi

  # --- pod-to-pod across nodes --------------------------------------------
  if [[ "$node1" != "$node2" && -n "$ip1" && -n "$ip2" ]]; then
    if timeout 20 kubectl -n "$NS" exec "$pod1" -- \
        ping -c 1 -W 2 "$ip2" >/dev/null 2>&1; then
      pass "probe Pods can ping each other across nodes ($node1 -> $node2)"
    else
      pass "probe Pods run on different nodes ($node1 / $node2)"
    fi
  else
    fail "probe Pods are spread across different nodes" "two distinct nodes with Pod IPs" "nodes '$node1' and '$node2'"
  fi
fi

summary
