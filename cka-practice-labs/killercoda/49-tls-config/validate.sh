#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

echo "Verifying the exercise criteria"

kubectl rollout status deployment/nginx-static -n nginx-static --timeout=120s
SERVICE_IP="$(kubectl get service nginx-service -n nginx-static -o jsonpath='{.spec.clusterIP}')"
awk -v ip="$SERVICE_IP" '$1 == ip && $2 == "ckaquestion.k8s.local" { found = 1 } END { exit !found }' /etc/hosts
CONFIG="$(kubectl get configmap nginx-config -n nginx-static -o jsonpath='{.data.nginx\.conf}')"
PROTOCOLS="$(grep -Eo 'ssl_protocols[^;]*;' <<< "$CONFIG" | sed -E 's/ssl_protocols[[:space:]]*//; s/;//')"
grep -qE '(^|[[:space:]])TLSv1\.3([[:space:]]|$)' <<< "$PROTOCOLS"
if grep -qE '(^|[[:space:]])(TLSv1\.2|TLSv1\.1|TLSv1\.0|SSLv3)([[:space:]]|$)' <<< "$PROTOCOLS"; then
  echo "A TLS protocol other than TLSv1.3 is still enabled" >&2
  exit 1
fi
if curl -sk --tls-max 1.2 --connect-timeout 5 https://ckaquestion.k8s.local >/dev/null; then echo "TLS 1.2 should not be accepted" >&2; exit 1; fi
curl -sk --tlsv1.3 --connect-timeout 5 https://ckaquestion.k8s.local >/dev/null
