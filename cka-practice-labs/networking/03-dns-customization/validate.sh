#!/usr/bin/env bash
# Validates the "Cluster DNS customization" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n03
info "Validating CoreDNS customization and in-cluster name resolution..."

# --- CoreDNS health --------------------------------------------------------
desired=$(kubectl -n kube-system get deployment coredns \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
ready=$(kubectl -n kube-system get deployment coredns \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
if [[ -n "$desired" && -n "$ready" && "$ready" -ge "$desired" && "$ready" -gt 0 ]]; then
  pass "CoreDNS has $ready/$desired ready replica(s)"
else
  fail "CoreDNS is fully Ready" "${desired:-0} ready replicas" "${ready:-0} ready replicas"
fi

# --- api.internal. resolves to the backend ClusterIP -----------------------
svc_ip=$(kubectl -n "$NS" get service backend \
  -o jsonpath='{.spec.clusterIP}' 2>/dev/null || true)
if [[ -z "$svc_ip" ]]; then
  fail "Service $NS/backend exists" "resource exists / setup.sh has been run" "not found"
else
  out=$(timeout 20 kubectl -n "$NS" exec client -- \
    nslookup api.internal. 2>&1 || true)
  check_contains "Pod client resolves api.internal. to $svc_ip" "$out" "$svc_ip"
fi

# --- Existing cluster DNS still works --------------------------------------
if timeout 20 kubectl -n "$NS" exec client -- \
    nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1; then
  pass "Pod client still resolves kubernetes.default.svc.cluster.local"
else
  fail "Pod client resolves kubernetes.default.svc.cluster.local" "nslookup succeeds" "resolution failed"
fi

# --- Forbidden shortcuts ---------------------------------------------------
ns_exists=$(kubectl get namespace "$NS" -o name 2>/dev/null || true)
api_svc=$(kubectl -n "$NS" get service api --ignore-not-found -o name 2>/dev/null || true)
if [[ -z "$ns_exists" ]]; then
  fail "No Service named api exists in namespace $NS" "namespace $NS exists without a Service named api" "namespace $NS not found"
elif [[ -z "$api_svc" ]]; then
  pass "No Service named api exists in namespace $NS"
else
  fail "No Service named api exists in namespace $NS" "no such resource" "Service api exists"
fi

api_pod=$(kubectl -n "$NS" get pod api --ignore-not-found -o name 2>/dev/null || true)
if [[ -z "$ns_exists" ]]; then
  fail "No Pod named api exists in namespace $NS" "namespace $NS exists without a Pod named api" "namespace $NS not found"
elif [[ -z "$api_pod" ]]; then
  pass "No Pod named api exists in namespace $NS"
else
  fail "No Pod named api exists in namespace $NS" "no such resource" "Pod api exists"
fi

# --- Workloads untouched ---------------------------------------------------
backend_ready=$(kubectl -n "$NS" get deployment backend \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
check_eq "Deployment backend still has 1 ready replica" "$backend_ready" "1"

summary
