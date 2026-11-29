#!/usr/bin/env bash
# Validates the "Control-plane certificate renewal" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd openssl

CERT_FILE=/etc/kubernetes/pki/apiserver.crt
EXP_FILE="$SCRIPT_DIR/cert-expiration.txt"

info "Checking the expiration report file..."
if [[ -f "$EXP_FILE" ]]; then
  pass "cert-expiration.txt exists in the exercise directory"
  if grep -q 'apiserver' "$EXP_FILE"; then
    pass "cert-expiration.txt contains the apiserver certificate entry"
  else
    fail "cert-expiration.txt contains an apiserver entry" "a line mentioning 'apiserver'" "no matching entry"
  fi
else
  fail "cert-expiration.txt exists in $SCRIPT_DIR" "resource exists / setup.sh has been run" "not found"
fi

info "Checking the API server certificate validity..."
cert_check_ok=1
if [[ -r "$CERT_FILE" ]]; then
  if openssl x509 -checkend 25920000 -noout -in "$CERT_FILE" >/dev/null 2>&1; then
    cert_check_ok=0
  fi
elif command -v sudo >/dev/null 2>&1 &&
  sudo -n true >/dev/null 2>&1; then
  if sudo -n openssl x509 -checkend 25920000 -noout -in "$CERT_FILE" >/dev/null 2>&1; then
    cert_check_ok=0
  fi
fi
if [[ $cert_check_ok -eq 0 ]]; then
  pass "apiserver.crt is valid for at least 300 more days"
else
  fail "apiserver.crt is valid for at least 300 more days" ">= 300 days remaining" "expires sooner or file unreadable"
fi

info "Checking the control-plane static Pods and the API..."
api_ready_count=$(kubectl -n kube-system get pods -l component=kube-apiserver \
  -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
  | grep -c '^True$' || true)
if [[ "${api_ready_count:-0}" -ge 1 ]]; then
  pass "The kube-apiserver static Pod is Ready"
else
  fail "The kube-apiserver static Pod is Ready" "Ready=True" "not Ready"
fi

if kubectl get --raw=/readyz >/dev/null 2>&1; then
  pass "kubectl get --raw=/readyz succeeds"
else
  fail "kubectl get --raw=/readyz succeeds" "exit 0 (/readyz returns ok)" "request failed"
fi

summary
