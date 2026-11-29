#!/usr/bin/env bash
# Validates the "Name resolution" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t08
info "Validating CoreDNS and in-cluster name resolution..."

desired=$(kubectl -n kube-system get deployment coredns \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
ready=$(kubectl -n kube-system get deployment coredns \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
if [[ -n "$desired" && -n "$ready" && "$ready" -ge "$desired" && "$ready" -gt 0 ]]; then
  pass "CoreDNS has $ready/$desired ready replica(s)"
else
  fail "CoreDNS is fully Ready" "ready replicas == desired replicas (>0)" "${ready:-0}/${desired:-0} ready"
fi

svc_ip=$(kubectl -n "$NS" get service web -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
if [[ -z "$svc_ip" ]]; then
  fail "Service $NS/web exists" "resource exists / setup.sh has been run" "not found"
else
  out=$(timeout 15 kubectl -n "$NS" exec client -- \
    nslookup "web.$NS.svc.cluster.local" 2>/dev/null || true)
  check_contains "Pod client resolves web.$NS.svc.cluster.local to $svc_ip" "$out" "$svc_ip"
fi

if timeout 15 kubectl -n "$NS" exec client -- \
    nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1; then
  pass "Pod client resolves kubernetes.default.svc.cluster.local"
else
  fail "Pod client resolves kubernetes.default.svc.cluster.local" "nslookup succeeds" "resolution failed"
fi

endpoints=$(endpoint_count "$NS" web)
if [[ "${endpoints:-0}" -ge 2 ]]; then
  pass "Service web publishes $endpoints ready endpoint(s)"
else
  fail "Service web publishes at least 2 ready endpoints" ">= 2" "${endpoints:-0}"
fi

summary
