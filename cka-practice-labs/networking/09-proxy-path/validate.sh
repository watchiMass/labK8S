#!/usr/bin/env bash
# Validates the "Proxy path" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS=cka-n09

info "Validating the kube-proxy IPVS configuration and Service reachability..."

# --- ConfigMap mode ---------------------------------------------------------
mode=$(kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.mode}' 2>/dev/null || true)
check_eq "kube-proxy ConfigMap mode is ipvs" "$mode" "ipvs"

# --- DaemonSet readiness on every node --------------------------------------
desired=$(kubectl -n kube-system get daemonset kube-proxy \
  -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || true)
ready=$(kubectl -n kube-system get daemonset kube-proxy \
  -o jsonpath='{.status.numberReady}' 2>/dev/null || true)
if [[ "$desired" =~ ^[0-9]+$ && "$ready" =~ ^[0-9]+$ ]] \
    && (( desired > 0 && ready == desired )); then
  pass "kube-proxy Pods are Ready on all nodes ($ready/$desired)"
else
  fail "kube-proxy is Ready on all nodes" "all scheduled kube-proxy Pods Ready" "ready='${ready:-0}', desired='${desired:-0}'"
fi

# --- mode.txt ---------------------------------------------------------------
mode_txt=""
if [[ -f "$SCRIPT_DIR/mode.txt" ]]; then
  mode_txt=$(tr '[:upper:]' '[:lower:]' < "$SCRIPT_DIR/mode.txt")
fi
check_contains "mode.txt contains ipvs" "$mode_txt" "ipvs"

# --- Service still reachable from client ------------------------------------
body=$(timeout 20 kubectl -n "$NS" exec client -- \
  wget -q -O - -T 5 "http://web.$NS.svc.cluster.local/" 2>/dev/null \
  | tr -d '\r\n' || true)
check_contains "Pod client receives the nginx page from Service web" "$body" "nginx"

summary
