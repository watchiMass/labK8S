#!/usr/bin/env bash
# Validates the "Ingress" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=echo-sound

check_eq "Service echo-service is of type NodePort" \
  "$(kubectl -n "$NS" get service echo-service -o jsonpath='{.spec.type}' 2>/dev/null || true)" \
  "NodePort"

check_eq "Service echo-service exposes port 8080" \
  "$(kubectl -n "$NS" get service echo-service \
    -o jsonpath='{.spec.ports[?(@.port==8080)].port}' 2>/dev/null || true)" \
  "8080"

check_eq "Service echo-service uses TCP protocol on port 8080" \
  "$(kubectl -n "$NS" get service echo-service \
    -o jsonpath='{.spec.ports[?(@.port==8080)].protocol}' 2>/dev/null || true)" \
  "TCP"

node_port=$(kubectl -n "$NS" get service echo-service \
  -o jsonpath='{.spec.ports[?(@.port==8080)].nodePort}' 2>/dev/null || true)
check "Service echo-service has an allocated nodePort" test -n "$node_port"

ingress_class=$(kubectl -n "$NS" get ingress echo \
  -o jsonpath='{.spec.ingressClassName}' 2>/dev/null || true)
check "Ingress echo sets spec.ingressClassName" test -n "$ingress_class"
check "The IngressClass referenced by Ingress echo exists" \
  bash -c '[[ -n "$1" ]] && kubectl get ingressclass "$1" >/dev/null 2>&1' _ "$ingress_class"

check_eq "Ingress echo includes a rule for host example.org" \
  "$(kubectl -n "$NS" get ingress echo \
    -o jsonpath='{.spec.rules[?(@.host=="example.org")].host}' 2>/dev/null || true)" \
  "example.org"

paths=$(kubectl -n "$NS" get ingress echo \
  -o jsonpath='{range .spec.rules[?(@.host=="example.org")].http.paths[*]}{.path}{"\n"}{end}' \
  2>/dev/null || true)
check_eq "Ingress echo serves path /echo for host example.org" \
  "$(printf '%s\n' "$paths" | grep -Fx '/echo' || true)" "/echo"

summary
