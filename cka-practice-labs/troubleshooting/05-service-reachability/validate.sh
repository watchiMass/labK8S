#!/usr/bin/env bash
# Validates the "Service reachability" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t05
info "Validating Service $NS/web, its endpoints and end-to-end traffic..."

svc_type=$(kubectl -n "$NS" get service web -o jsonpath='{.spec.type}' 2>/dev/null || true)
check_eq "Service web exists and is of type ClusterIP" "$svc_type" "ClusterIP"

svc_port=$(kubectl -n "$NS" get service web \
  -o jsonpath='{.spec.ports[?(@.name=="http")].port}' 2>/dev/null || true)
check_eq "Service web exposes port 80" "$svc_port" "80"

want_ip=$(cat "$SCRIPT_DIR/clusterip.txt" 2>/dev/null || true)
got_ip=$(kubectl -n "$NS" get service web -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
if [[ -z "$want_ip" ]]; then
  fail "clusterip.txt exists" "resource exists / setup.sh has been run" "not found"
else
  check_eq "Service web keeps its original ClusterIP" "$got_ip" "$want_ip"
fi

ready_endpoints=$(kubectl -n "$NS" get endpointslices \
  -l "kubernetes.io/service-name=web" \
  -o jsonpath='{range .items[*].endpoints[?(@.conditions.ready==true)]}{.addresses[0]}{"\n"}{end}' 2>/dev/null \
  | sed '/^$/d' | wc -l | tr -d ' ')
if [[ "$ready_endpoints" -ge 2 ]]; then
  pass "Service web publishes 2 ready endpoints ($ready_endpoints found)"
else
  fail "Service web publishes 2 ready endpoints" "2" "$ready_endpoints"
fi

image=$(kubectl -n "$NS" get deployment web \
  -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
check_eq "Deployment web still runs nginx:1.27-alpine" "$image" "nginx:1.27-alpine"

pod_label=$(kubectl -n "$NS" get deployment web \
  -o jsonpath='{.spec.template.metadata.labels.app}' 2>/dev/null || true)
check_eq "Deployment web keeps the label app=web on its pods" "$pod_label" "web"

replicas=$(kubectl -n "$NS" get deployment web -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
check_eq "Deployment web still has 2 replicas" "$replicas" "2"

ready_replicas=$(kubectl -n "$NS" get deployment web \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment web still has 2 ready replicas" "$ready_replicas" "2"

client_phase=$(pod_phase "$NS" client)
check_eq "Pod client is still Running" "$client_phase" "Running"

http_code=$(kubectl -n "$NS" exec client -- \
  curl -fsS --max-time 5 -o /dev/null -w '%{http_code}' \
  "http://web.$NS.svc.cluster.local/" 2>/dev/null || true)
check_eq "Pod client receives HTTP 200 from the Service" "$http_code" "200"

summary
