#!/usr/bin/env bash
set -euo pipefail

NAMESPACE=exercise-30
PORT="${PORT:-18443}"
CONFIG="$(kubectl get configmap tls-config -n "$NAMESPACE" -o jsonpath='{.data.nginx\.conf}')"
PROTOCOLS="$(grep -Eo 'ssl_protocols[^;]*;' <<< "$CONFIG" | sed -E 's/ssl_protocols[[:space:]]*//; s/;//')"
for proto in TLSv1.2 TLSv1.3; do
  grep -qE "(^|[[:space:]])$proto([[:space:]]|$)" <<< "$PROTOCOLS" || {
    echo "Protocol $proto is missing from ssl_protocols" >&2
    exit 1
  }
done
if grep -qE '(^|[[:space:]])(TLSv1\.0|TLSv1\.1|SSLv3)([[:space:]]|$)' <<< "$PROTOCOLS"; then
  echo "A deprecated TLS protocol is still enabled" >&2
  exit 1
fi
kubectl rollout status deployment/tls-web -n "$NAMESPACE" --timeout=120s

kubectl port-forward --address 127.0.0.1 \
  -n "$NAMESPACE" service/tls-service "$PORT:443" >/tmp/cka-exercise-30-port-forward.log 2>&1 &
PORT_FORWARD_PID=$!
trap 'kill "$PORT_FORWARD_PID" 2>/dev/null || true; rm -f /tmp/cka-exercise-30-port-forward.log' EXIT

ready=false
for _ in {1..20}; do
  if (echo >/dev/tcp/127.0.0.1/"$PORT") >/dev/null 2>&1; then
    ready=true
    break
  fi
  sleep 1
done
if [[ "$ready" != true ]]; then
  cat /tmp/cka-exercise-30-port-forward.log >&2
  echo "The port-forward did not start." >&2
  exit 1
fi

curl -ksS --connect-timeout 5 --tlsv1.2 --tls-max 1.2 "https://127.0.0.1:$PORT/" >/dev/null
curl -ksS --connect-timeout 5 --tlsv1.3 --tls-max 1.3 "https://127.0.0.1:$PORT/" >/dev/null
echo "TLS 1.2 and TLS 1.3 work."
