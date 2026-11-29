#!/usr/bin/env bash
# Validates the "Ingress routing" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n04
NODEPORT_FILE="$SCRIPT_DIR/nodeport.txt"
NODEIP_FILE="$SCRIPT_DIR/nodeip.txt"

info "Validating Ingress apps and HTTP routing in namespace $NS..."

ingress_path() {
  local path="$1" field="$2"
  kubectl -n "$NS" get ingress apps \
    -o jsonpath="{.spec.rules[*].http.paths[?(@.path==\"$path\")].$field}" 2>/dev/null || true
}

ingress_port() {
  local path="$1" svc="$2" num pname
  num=$(ingress_path "$path" "backend.service.port.number")
  if [[ -z "$num" ]]; then
    pname=$(ingress_path "$path" "backend.service.port.name")
    if [[ -n "$pname" ]]; then
      num=$(kubectl -n "$NS" get service "$svc" \
        -o jsonpath="{.spec.ports[?(@.name==\"$pname\")].port}" 2>/dev/null || true)
    fi
  fi
  printf '%s\n' "$num"
}

# --- Ingress definition ----------------------------------------------------
hosts=$(kubectl -n "$NS" get ingress apps \
  -o jsonpath='{range .spec.rules[*]}{.host}{"\n"}{end}' 2>/dev/null || true)
check_contains "Ingress apps declares host apps.example.com" "$hosts" "apps.example.com"

check_eq "Ingress apps has path /a backed by Service app-a" \
  "$(ingress_path /a backend.service.name)" "app-a"
check_eq "Ingress apps has path /b backed by Service app-b" \
  "$(ingress_path /b backend.service.name)" "app-b"

check_eq "Ingress path /a uses Prefix matching" \
  "$(ingress_path /a pathType)" "Prefix"
check_eq "Ingress path /b uses Prefix matching" \
  "$(ingress_path /b pathType)" "Prefix"

check_eq "Ingress path /a forwards to port 80" "$(ingress_port /a app-a)" "80"
check_eq "Ingress path /b forwards to port 80" "$(ingress_port /b app-b)" "80"

# --- Backend Services untouched -------------------------------------------
check_eq "Service app-a still exposes port 80" \
  "$(kubectl -n "$NS" get service app-a -o jsonpath='{.spec.ports[0].port}' 2>/dev/null || true)" "80"
check_eq "Service app-a still targets port 5678" \
  "$(kubectl -n "$NS" get service app-a -o jsonpath='{.spec.ports[0].targetPort}' 2>/dev/null || true)" "5678"
check_eq "Service app-b still exposes port 80" \
  "$(kubectl -n "$NS" get service app-b -o jsonpath='{.spec.ports[0].port}' 2>/dev/null || true)" "80"
check_eq "Service app-b still targets port 5678" \
  "$(kubectl -n "$NS" get service app-b -o jsonpath='{.spec.ports[0].targetPort}' 2>/dev/null || true)" "5678"

# --- Node IP and NodePort -------------------------------------------------
node_port=$(cat "$NODEPORT_FILE" 2>/dev/null || true)
if [[ -z "$node_port" ]]; then
  node_port=$(kubectl -n ingress-nginx get service ingress-nginx-controller \
    -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}' 2>/dev/null || true)
fi

node_ip=$(cat "$NODEIP_FILE" 2>/dev/null || true)
if [[ -z "$node_ip" ]]; then
  node=$(controlplane_node)
  if [[ -z "$node" ]]; then
    node=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
  fi
  if [[ -n "$node" ]]; then
    node_ip=$(node_internal_ip "$node")
  fi
fi

# --- HTTP through the Ingress ---------------------------------------------
if [[ -z "$node_ip" || -z "$node_port" ]]; then
  fail "Node IP and ingress HTTP NodePort are available" "both values resolved / setup.sh has been run" "node_ip='${node_ip:-}', node_port='${node_port:-}'"
else
  body_a=$(timeout 20 kubectl -n "$NS" exec client -- \
    curl -fsS --max-time 5 -H 'Host: apps.example.com' \
    "http://$node_ip:$node_port/a" 2>/dev/null | tr -d '\r\n' || true)
  check_contains "Pod client gets app-a from /a through the Ingress" "$body_a" "app-a"

  body_b=$(timeout 20 kubectl -n "$NS" exec client -- \
    curl -fsS --max-time 5 -H 'Host: apps.example.com' \
    "http://$node_ip:$node_port/b" 2>/dev/null | tr -d '\r\n' || true)
  check_contains "Pod client gets app-b from /b through the Ingress" "$body_b" "app-b"
fi

summary
