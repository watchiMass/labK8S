#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-19

for deploy in web-app api-app; do
  value=$(kubectl -n "$NS" get deployment "$deploy" -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
  check_eq "Deployment $deploy has 2 replicas" "$value" "2"

  value=$(kubectl -n "$NS" get deployment "$deploy" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
  check_eq "Deployment $deploy has 2 ready replicas" "$value" "2"
done

value=$(kubectl -n "$NS" get service web-service \
  -o jsonpath='{range .spec.ports[*]}{.port}{"|"}{.targetPort}{"\n"}{end}' 2>/dev/null || true)
check "Service web-service maps port 80 to targetPort 80" \
  bash -c 'printf "%s\n" "$1" | grep -Fxq "80|80"' _ "$value"

value=$(kubectl -n "$NS" get service api-service \
  -o jsonpath='{range .spec.ports[*]}{.port}{"|"}{.targetPort}{"\n"}{end}' 2>/dev/null || true)
check "Service api-service maps port 8080 to targetPort 80" \
  bash -c 'printf "%s\n" "$1" | grep -Fxq "8080|80"' _ "$value"

for svc in web-service api-service; do
  ready=$(kubectl -n "$NS" get endpointslices \
    -l "kubernetes.io/service-name=$svc" -o json 2>/dev/null | python3 -c '
import json, sys
items = json.load(sys.stdin)["items"]
ready = {
    address
    for slice in items
    for endpoint in slice.get("endpoints", [])
    if endpoint.get("conditions", {}).get("ready") is True
    for address in endpoint.get("addresses", [])
}
print(len(ready))
' 2>/dev/null || true)
  check "Service $svc has ready endpoints" test "${ready:-0}" -gt 0
done

value=$(kubectl -n "$NS" get ingress app-ingress -o jsonpath='{.spec.ingressClassName}' 2>/dev/null || true)
check "Ingress app-ingress declares an ingressClassName" test -n "$value"

paths=$(kubectl -n "$NS" get ingress app-ingress \
  -o jsonpath='{range .spec.rules[*].http.paths[*]}{.path}{"|"}{.backend.service.name}{"|"}{.backend.service.port.number}{"|"}{.pathType}{"\n"}{end}' \
  2>/dev/null || true)

value=$(printf '%s\n' "$paths" | grep -Fx '/|web-service|80|Prefix' || true)
check_eq "Ingress routes / to web-service:80 (Prefix)" "$value" "/|web-service|80|Prefix"

value=$(printf '%s\n' "$paths" \
  | awk -F'|' '($1 == "/api" || index($1, "/api/") == 1) && $2 == "api-service" && $3 == "8080" && $4 == "Prefix"' || true)
check "Ingress routes /api to api-service:8080 (Prefix)" test -n "$value"

summary
