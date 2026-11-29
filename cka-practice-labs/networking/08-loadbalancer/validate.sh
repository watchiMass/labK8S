#!/usr/bin/env bash
# Validates the "Load balancer" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd curl

NS=cka-n08
POOL_RANGE="192.168.56.200-192.168.56.210"

info "Validating MetalLB configuration and Service web-lb..."

# --- IPAddressPool ----------------------------------------------------------
addresses=$(kubectl -n metallb-system get ipaddresspool lab-pool \
  -o jsonpath='{.spec.addresses[*]}' 2>/dev/null || true)
check_eq "IPAddressPool lab-pool covers $POOL_RANGE" "$addresses" "$POOL_RANGE"

# --- L2Advertisement --------------------------------------------------------
advertised_pools=$(kubectl -n metallb-system get l2advertisement lab-l2 \
  -o jsonpath='{.spec.ipAddressPools[*]}' 2>/dev/null || true)
check_contains "L2Advertisement lab-l2 references lab-pool" \
  "$advertised_pools" "lab-pool"

# --- Service web-lb ---------------------------------------------------------
svc_type=$(kubectl -n "$NS" get service web-lb \
  -o jsonpath='{.spec.type}' 2>/dev/null || true)
check_eq "Service web-lb exists and is of type LoadBalancer" "$svc_type" "LoadBalancer"

svc_port=$(kubectl -n "$NS" get service web-lb \
  -o jsonpath='{.spec.ports[0].port}' 2>/dev/null || true)
check_eq "Service web-lb exposes port 80" "$svc_port" "80"

svc_target=$(kubectl -n "$NS" get service web-lb \
  -o jsonpath='{.spec.ports[0].targetPort}' 2>/dev/null || true)
if [[ -z "$svc_type" ]]; then
  fail "Service web-lb targets port 80" "Service web-lb exists and targets port 80" "Service not found"
elif [[ -z "$svc_target" || "$svc_target" == "80" ]]; then
  pass "Service web-lb targets port 80"
else
  fail "Service web-lb targets port 80" "80" "$svc_target"
fi

selector=$(kubectl -n "$NS" get service web-lb \
  -o jsonpath='{.spec.selector.app}' 2>/dev/null || true)
check_eq "Service web-lb selects the web Pods (app=web)" "$selector" "web"

endpoints=$(endpoint_count "$NS" web-lb)
check_eq "Service web-lb publishes 2 ready endpoints" "$endpoints" "2"

# --- EXTERNAL-IP inside the pool -------------------------------------------
ext_ip=""
for _ in $(seq 1 30); do
  ext_ip=$(kubectl -n "$NS" get service web-lb \
    -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)
  if [[ -n "$ext_ip" ]]; then
    break
  fi
  sleep 2
done

if [[ -z "$ext_ip" ]]; then
  fail "Service web-lb has an EXTERNAL-IP" "an IP from $POOL_RANGE" "none (still pending)"
else
  if [[ "$ext_ip" == 192.168.56.* ]]; then
    last_octet="${ext_ip##*.}"
    if [[ "$last_octet" =~ ^[0-9]+$ ]] && (( 10#$last_octet >= 200 && 10#$last_octet <= 210 )); then
      pass "Service web-lb has EXTERNAL-IP $ext_ip inside $POOL_RANGE"
    else
      fail "Service web-lb EXTERNAL-IP is inside $POOL_RANGE" "an IP within $POOL_RANGE" "$ext_ip"
    fi
  else
    fail "Service web-lb EXTERNAL-IP is inside $POOL_RANGE" "an IP within $POOL_RANGE" "$ext_ip"
  fi
fi

# --- HTTP through the external IP ------------------------------------------
if [[ -n "$ext_ip" ]]; then
  http_code=""
  for _ in $(seq 1 20); do
    http_code=$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' \
      "http://$ext_ip/" 2>/dev/null || true)
    if [[ "$http_code" == "200" ]]; then
      break
    fi
    sleep 2
  done
  check_eq "HTTP request to http://$ext_ip/ from the control plane returns 200" \
    "$http_code" "200"
fi

summary
