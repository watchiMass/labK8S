#!/usr/bin/env bash
# Validates the "TLS and isolation" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd curl
need_cmd timeout

NS=cka-n11

info "Validating the TLS Secret, the Ingress and the isolation policy..."

# --- TLS Secret ------------------------------------------------------------
secret_type=$(kubectl -n "$NS" get secret web-tls -o jsonpath='{.type}' 2>/dev/null || true)
check_eq "Secret web-tls exists and is a kubernetes.io/tls Secret" \
  "$secret_type" "kubernetes.io/tls"

secret_crt=$(kubectl -n "$NS" get secret web-tls \
  -o jsonpath='{.data.tls\.crt}' 2>/dev/null || true)
secret_key=$(kubectl -n "$NS" get secret web-tls \
  -o jsonpath='{.data.tls\.key}' 2>/dev/null || true)
if [[ -n "$secret_crt" ]]; then
  pass "Secret web-tls contains tls.crt"
else
  fail "Secret web-tls contains tls.crt" "tls.crt key present" "missing"
fi
if [[ -n "$secret_key" ]]; then
  pass "Secret web-tls contains tls.key"
else
  fail "Secret web-tls contains tls.key" "tls.key key present" "missing"
fi

# --- Ingress ---------------------------------------------------------------
tls_secret=$(kubectl -n "$NS" get ingress web-tls \
  -o jsonpath='{.spec.tls[0].secretName}' 2>/dev/null || true)
check_eq "Ingress web-tls uses TLS Secret web-tls" "$tls_secret" "web-tls"

tls_hosts=$(kubectl -n "$NS" get ingress web-tls \
  -o jsonpath='{.spec.tls[0].hosts[*]}' 2>/dev/null || true)
check_contains "Ingress web-tls declares the TLS host secure.example.com" \
  "$tls_hosts" "secure.example.com"

rule_host=$(kubectl -n "$NS" get ingress web-tls \
  -o jsonpath='{.spec.rules[0].host}' 2>/dev/null || true)
check_eq "Ingress web-tls routes the host secure.example.com" \
  "$rule_host" "secure.example.com"

rule_path=$(kubectl -n "$NS" get ingress web-tls \
  -o jsonpath='{.spec.rules[0].http.paths[0].path}' 2>/dev/null || true)
ingress_exists=$(kubectl -n "$NS" get ingress web-tls -o name 2>/dev/null || true)
if [[ -n "$ingress_exists" && -z "$rule_path" ]]; then
  rule_path="/"
fi
check_eq "Ingress web-tls uses path /" "$rule_path" "/"

backend_name=$(kubectl -n "$NS" get ingress web-tls \
  -o jsonpath='{.spec.rules[0].http.paths[0].backend.service.name}' 2>/dev/null || true)
check_eq "Ingress web-tls sends traffic to Service web" "$backend_name" "web"

backend_port=$(kubectl -n "$NS" get ingress web-tls \
  -o jsonpath='{.spec.rules[0].http.paths[0].backend.service.port.number}' 2>/dev/null || true)
check_eq "Ingress web-tls targets Service port 80" "$backend_port" "80"

# --- HTTPS through the controller -----------------------------------------
https_port=$(cat "$SCRIPT_DIR/https-nodeport.txt" 2>/dev/null || true)
node_ip=$(cat "$SCRIPT_DIR/nodeip.txt" 2>/dev/null || true)
if [[ -z "$https_port" || -z "$node_ip" ]]; then
  fail "https-nodeport.txt and nodeip.txt are present" "resource exists / setup.sh has been run" "not found"
else
  body=$(curl -ksS --max-time 15 \
    --resolve "secure.example.com:${https_port}:${node_ip}" \
    "https://secure.example.com:${https_port}/" 2>/dev/null | tr -d '\r\n' || true)
  check_contains "HTTPS through ingress-nginx returns 'web'" "$body" "web"
fi

# --- Direct access from client is blocked ---------------------------------
client_ready=$(kubectl -n "$NS" get pod client \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
web_policy=$(kubectl -n "$NS" get networkpolicy web-ingress -o name 2>/dev/null || true)
web_endpoints=$(endpoint_count "$NS" web)
if [[ -z "$web_policy" || "$client_ready" != "True" || "${web_endpoints:-0}" -lt 1 ]]; then
  fail "client is blocked from reaching the web Service directly" "NetworkPolicy web-ingress exists, Pod client Ready and Service web has ready endpoints" "policy='${web_policy:-not found}', ready='${client_ready:-not found}', web endpoints='${web_endpoints:-0}'"
elif timeout 20 kubectl -n "$NS" exec client -- \
    wget -q -O - -T 4 "http://web.$NS.svc.cluster.local/" >/dev/null 2>&1; then
  fail "client is blocked from reaching the web Service directly" "connection blocked" "connection succeeded"
else
  pass "client is blocked from reaching the web Service directly"
fi

# --- Isolation policy ------------------------------------------------------
np_name=$(kubectl -n "$NS" get networkpolicy web-ingress \
  -o jsonpath='{.metadata.name}' 2>/dev/null || true)
check_eq "NetworkPolicy web-ingress exists" "$np_name" "web-ingress"

summary
