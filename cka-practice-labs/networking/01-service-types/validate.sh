#!/usr/bin/env bash
# Validates the "Service types" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n01
info "Validating the three Services in namespace $NS..."

svc_field() {
  local name="$1" path="$2"
  kubectl -n "$NS" get service "$name" -o jsonpath="$path" 2>/dev/null || true
}

# --- web-cluster -----------------------------------------------------------
check_eq "Service web-cluster exists and is of type ClusterIP" \
  "$(svc_field web-cluster '{.spec.type}')" "ClusterIP"
check_eq "Service web-cluster exposes port 80" \
  "$(svc_field web-cluster '{.spec.ports[0].port}')" "80"
check_eq "Service web-cluster targets container port 80" \
  "$(svc_field web-cluster '{.spec.ports[0].targetPort}')" "80"

# --- web-node --------------------------------------------------------------
check_eq "Service web-node exists and is of type NodePort" \
  "$(svc_field web-node '{.spec.type}')" "NodePort"
check_eq "Service web-node exposes port 80" \
  "$(svc_field web-node '{.spec.ports[0].port}')" "80"
check_eq "Service web-node targets container port 80" \
  "$(svc_field web-node '{.spec.ports[0].targetPort}')" "80"
check_eq "Service web-node uses nodePort 30080" \
  "$(svc_field web-node '{.spec.ports[0].nodePort}')" "30080"

# --- web-headless ----------------------------------------------------------
check_eq "Service web-headless has clusterIP None" \
  "$(svc_field web-headless '{.spec.clusterIP}')" "None"
check_eq "Service web-headless exposes port 80" \
  "$(svc_field web-headless '{.spec.ports[0].port}')" "80"

# --- endpoints -------------------------------------------------------------
for svc in web-cluster web-node web-headless; do
  count=$(endpoint_count "$NS" "$svc")
  if [[ "${count:-0}" -ge 2 ]]; then
    pass "Service $svc publishes $count ready endpoint(s)"
  else
    fail "Service $svc publishes at least 2 ready endpoints" "2 or more ready endpoints" "${count:-0}"
  fi
done

# --- HTTP through the ClusterIP Service ------------------------------------
cluster_code=$(timeout 20 kubectl -n "$NS" exec client -- \
  curl -fsS --max-time 5 -o /dev/null -w '%{http_code}' \
  "http://web-cluster.$NS.svc.cluster.local/" 2>/dev/null || true)
check_eq "Pod client receives HTTP 200 from web-cluster" "$cluster_code" "200"

# --- HTTP through the NodePort Service -------------------------------------
node=$(controlplane_node)
if [[ -z "$node" ]]; then
  node=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
fi
node_ip=""
if [[ -n "$node" ]]; then
  node_ip=$(node_internal_ip "$node")
fi

if [[ -z "$node_ip" ]]; then
  fail "Node IP is available for the NodePort check" "node InternalIP resolved / setup.sh has been run" "not found"
else
  nodeport_code=$(timeout 20 kubectl -n "$NS" exec client -- \
    curl -fsS --max-time 5 -o /dev/null -w '%{http_code}' \
    "http://$node_ip:30080/" 2>/dev/null || true)
  check_eq "Pod client receives HTTP 200 from ${node_ip}:30080" "$nodeport_code" "200"
fi

# --- DNS for the headless Service ------------------------------------------
pod_ips=$(kubectl -n "$NS" get pods -l app=web \
  -o jsonpath='{range .items[*]}{.status.podIP}{"\n"}{end}' 2>/dev/null \
  | sed '/^$/d' || true)
ip_count=$(printf '%s\n' "$pod_ips" | sed '/^$/d' | wc -l | tr -d ' ')

if [[ "${ip_count:-0}" -lt 2 ]]; then
  fail "Both web Pod IPs are available for the headless DNS check" "2 Pod IPs" "${ip_count:-0}"
else
  dns_out=$(timeout 20 kubectl -n "$NS" exec dns-client -- \
    nslookup "web-headless.$NS.svc.cluster.local" 2>&1 || true)
  while IFS= read -r ip; do
    [[ -n "$ip" ]] || continue
    check_contains "Headless DNS returns web Pod IP $ip" "$dns_out" "$ip"
  done <<< "$pod_ips"
fi

summary
