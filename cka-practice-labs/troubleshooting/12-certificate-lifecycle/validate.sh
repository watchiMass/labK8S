#!/usr/bin/env bash
# Validates the "Certificate lifecycle" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

PKI=/etc/kubernetes/pki
CA_FILE="$SCRIPT_DIR/ca.sha256"
info "Validating the control-plane certificate renewal..."

# 300 days = 25920000 seconds.
if openssl x509 -checkend 25920000 -noout -in "$PKI/apiserver.crt" >/dev/null 2>&1; then
  pass "apiserver.crt is valid for at least 300 days"
else
  fail "apiserver.crt is valid for at least 300 days" ">= 300 days remaining" "expires sooner or file unreadable"
fi

if openssl x509 -checkend 25920000 -noout -in "$PKI/etcd/server.crt" >/dev/null 2>&1; then
  pass "etcd server.crt is valid for at least 300 days"
else
  fail "etcd server.crt is valid for at least 300 days" ">= 300 days remaining" "expires sooner or file unreadable"
fi

if [[ -s "$CA_FILE" ]]; then
  want_ca=$(sed -n '1p' "$CA_FILE")
  want_etcd_ca=$(sed -n '2p' "$CA_FILE")
  got_ca=$(openssl x509 -in "$PKI/ca.crt" -noout -fingerprint -sha256 2>/dev/null \
    | sed 's/^[^=]*=//')
  got_etcd_ca=$(openssl x509 -in "$PKI/etcd/ca.crt" -noout -fingerprint -sha256 2>/dev/null \
    | sed 's/^[^=]*=//')
  check_eq "Cluster CA certificate was not replaced" "$got_ca" "$want_ca"
  check_eq "etcd CA certificate was not replaced" "$got_etcd_ca" "$want_etcd_ca"
else
  fail "ca.sha256 present and non-empty" "resource exists / setup.sh has been run" "not found or empty"
fi

pod_condition_ready() {
  local label="$1"
  [[ "$(kubectl -n kube-system get pods -l "$label" \
    -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
}
# The apiserver may restart once while it reloads the renewed certs; retry
# the readiness check briefly instead of taking a single sample.
for _ in 1 2 3 4 5; do
  if pod_condition_ready component=kube-apiserver && pod_condition_ready component=etcd; then
    break
  fi
  sleep 4
done

apiserver_ready=$(kubectl -n kube-system get pods -l component=kube-apiserver \
  -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "kube-apiserver static Pod is Ready" "$apiserver_ready" "True"

etcd_ready=$(kubectl -n kube-system get pods -l component=etcd \
  -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "etcd static Pod is Ready" "$etcd_ready" "True"

if kubectl get --raw=/readyz >/dev/null 2>&1; then
  pass "The Kubernetes API responds to /readyz"
else
  fail "The Kubernetes API responds to /readyz" "/readyz returns ok" "request failed"
fi

summary
