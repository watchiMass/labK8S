#!/usr/bin/env bash
# Validates the "TLS Configuration" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=nginx-static

check "Deployment nginx-static rolls out successfully" \
  kubectl -n "$NS" rollout status deployment/nginx-static --timeout=120s

service_ip=$(kubectl -n "$NS" get service nginx-service \
  -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
hosts_match=$(awk -v ip="${service_ip:-__missing__}" \
  '$1 == ip && $2 == "ckaquestion.k8s.local" { found = 1 } END { print (found ? "yes" : "no") }' \
  /etc/hosts 2>/dev/null || true)
check_eq "/etc/hosts maps ckaquestion.k8s.local to the nginx-service ClusterIP" \
  "$hosts_match" "yes"

config=$(kubectl -n "$NS" get configmap nginx-config \
  -o jsonpath='{.data.nginx\.conf}' 2>/dev/null || true)
protocols=$(grep -Eo 'ssl_protocols[^;]*;' <<< "$config" \
  | sed -E 's/ssl_protocols[[:space:]]*//; s/;//' || true)

check "NGINX ssl_protocols enables TLSv1.3" \
  bash -c 'grep -qE "(^|[[:space:]])TLSv1\.3([[:space:]]|$)" <<< "$1"' _ "$protocols"

check "NGINX ssl_protocols disables TLS 1.2 and older protocols" \
  bash -c '[[ -n "$1" ]] && ! grep -qE "(^|[[:space:]])(TLSv1\.2|TLSv1\.1|TLSv1\.0|SSLv3)([[:space:]]|$)" <<< "$1"' \
  _ "$protocols"

check "TLS 1.2 and older are rejected by https://ckaquestion.k8s.local" \
  bash -c 'curl -sk --tlsv1.3 --connect-timeout 5 https://ckaquestion.k8s.local >/dev/null 2>&1 \
    && ! curl -sk --tls-max 1.2 --connect-timeout 5 https://ckaquestion.k8s.local >/dev/null 2>&1'

check "TLS 1.3 is accepted by https://ckaquestion.k8s.local" \
  bash -c 'curl -sk --tlsv1.3 --connect-timeout 5 https://ckaquestion.k8s.local >/dev/null 2>&1'

summary
