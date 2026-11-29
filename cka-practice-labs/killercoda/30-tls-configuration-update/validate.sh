#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NAMESPACE=exercise-30
PORT="${PORT:-18443}"

CONFIG="$(kubectl get configmap tls-config -n "$NAMESPACE" -o jsonpath='{.data.nginx\.conf}' 2>/dev/null || true)"
PROTOCOLS="$(grep -Eo 'ssl_protocols[^;]*;' <<< "$CONFIG" | sed -E 's/ssl_protocols[[:space:]]*//; s/;//' || true)"

check "ssl_protocols enables TLSv1.2" \
  bash -c '[[ "$1" =~ (^|[[:space:]])TLSv1\.2([[:space:]]|$) ]]' _ "$PROTOCOLS"

check "ssl_protocols enables TLSv1.3" \
  bash -c '[[ "$1" =~ (^|[[:space:]])TLSv1\.3([[:space:]]|$) ]]' _ "$PROTOCOLS"

deprecated_protocols_disabled() {
  [[ -n "$PROTOCOLS" ]] || return 1
  ! [[ "$PROTOCOLS" =~ (^|[[:space:]])(TLSv1\.0|TLSv1\.1|SSLv3)([[:space:]]|$) ]]
}

check "ssl_protocols disables TLSv1.0, TLSv1.1 and SSLv3" deprecated_protocols_disabled

check "Deployment tls-web is rolled out" \
  kubectl rollout status deployment/tls-web -n "$NAMESPACE" --timeout=120s

PORT_FORWARD_LOG=/tmp/cka-exercise-30-port-forward.log
kubectl port-forward --address 127.0.0.1 \
  -n "$NAMESPACE" service/tls-service "$PORT:443" >"$PORT_FORWARD_LOG" 2>&1 &
PORT_FORWARD_PID=$!
trap 'kill "$PORT_FORWARD_PID" 2>/dev/null || true; rm -f "$PORT_FORWARD_LOG"' EXIT

ready=false
for _ in {1..20}; do
  if (echo >/dev/tcp/127.0.0.1/"$PORT") >/dev/null 2>&1; then
    ready=true
    break
  fi
  sleep 1
done

if [[ "$ready" == true ]]; then
  pass "Port-forward to tls-service is reachable on 127.0.0.1:$PORT"
else
  cat "$PORT_FORWARD_LOG" >&2
  fail "Port-forward to tls-service is reachable on 127.0.0.1:$PORT" \
    "TCP port accepting connections" "port-forward did not start"
fi

check "TLS 1.2 handshake succeeds" \
  curl -ksS --connect-timeout 5 --tlsv1.2 --tls-max 1.2 "https://127.0.0.1:$PORT/"

check "TLS 1.3 handshake succeeds" \
  curl -ksS --connect-timeout 5 --tlsv1.3 --tls-max 1.3 "https://127.0.0.1:$PORT/"

summary
