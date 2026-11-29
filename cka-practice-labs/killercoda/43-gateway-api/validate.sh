#!/usr/bin/env bash
# Validates the "Gateway API Migration" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

HOST=gateway.web.k8s.local

check_eq "Gateway web-gateway uses gatewayClassName nginx-class" \
  "$(kubectl get gateway web-gateway -o jsonpath='{.spec.gatewayClassName}' 2>/dev/null || true)" \
  "nginx-class"

check_eq "Gateway web-gateway has a listener for gateway.web.k8s.local" \
  "$(kubectl get gateway web-gateway \
    -o jsonpath="{.spec.listeners[?(@.hostname==\"$HOST\")].hostname}" 2>/dev/null || true)" \
  "$HOST"

check_eq "Gateway web-gateway terminates TLS on that listener" \
  "$(kubectl get gateway web-gateway \
    -o jsonpath="{.spec.listeners[?(@.hostname==\"$HOST\")].tls.mode}" 2>/dev/null || true)" \
  "Terminate"

check_eq "Gateway web-gateway references the web-tls certificate" \
  "$(kubectl get gateway web-gateway \
    -o jsonpath="{.spec.listeners[?(@.hostname==\"$HOST\")].tls.certificateRefs[?(@.name==\"web-tls\")].name}" \
    2>/dev/null || true)" \
  "web-tls"

route_hosts=$(kubectl get httproute web-route \
  -o jsonpath='{range .spec.hostnames[*]}{@}{"\n"}{end}' 2>/dev/null || true)
check_eq "HTTPRoute web-route includes hostname gateway.web.k8s.local" \
  "$(printf '%s\n' "$route_hosts" | grep -Fx "$HOST" || true)" "$HOST"

check_eq "HTTPRoute web-route is attached to Gateway web-gateway" \
  "$(kubectl get httproute web-route \
    -o jsonpath='{.spec.parentRefs[?(@.name=="web-gateway")].name}' 2>/dev/null || true)" \
  "web-gateway"

backend_refs=$(kubectl get httproute web-route \
  -o jsonpath='{range .spec.rules[*].backendRefs[*]}{.name}{":"}{.port}{"\n"}{end}' 2>/dev/null || true)
check_eq "HTTPRoute web-route routes to web-service on port 80" \
  "$(printf '%s\n' "$backend_refs" | grep -Fx 'web-service:80' || true)" "web-service:80"

summary
