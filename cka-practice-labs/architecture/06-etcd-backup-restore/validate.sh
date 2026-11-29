#!/usr/bin/env bash
# Validates the "etcd snapshot and restore" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a06
SNAPSHOT="$SCRIPT_DIR/etcd-backup.db"

info "Validating the etcd snapshot, the restored ConfigMap and the control plane..."

if [[ -s "$SNAPSHOT" ]]; then
  pass "Snapshot etcd-backup.db exists and is not empty"
else
  fail "Snapshot etcd-backup.db exists and is not empty" "resource exists / setup.sh has been run" "not found or empty"
fi

# Optional integrity check: only run it when etcdutl is available.
ETCDUTL_BIN="$(command -v etcdutl 2>/dev/null || true)"
if [[ -z "$ETCDUTL_BIN" ]]; then
  ETCDUTL_BIN="$(find "$CKA_REPO_ROOT/tools" -maxdepth 2 -type f -name etcdutl 2>/dev/null | head -n1 || true)"
fi

if [[ -n "$ETCDUTL_BIN" && -s "$SNAPSHOT" ]]; then
  if "$ETCDUTL_BIN" snapshot status "$SNAPSHOT" >/dev/null 2>&1; then
    pass "etcdutl can read the snapshot"
  elif command -v sudo >/dev/null 2>&1 \
    && sudo -n "$ETCDUTL_BIN" snapshot status "$SNAPSHOT" >/dev/null 2>&1; then
    pass "etcdutl can read the snapshot"
  else
    fail "etcd-backup.db is a valid etcd snapshot" "etcdutl snapshot status succeeds" "etcdutl snapshot status failed"
  fi
else
  info "etcdutl not available; skipping the optional snapshot integrity check."
fi

marker=$(kubectl -n "$NS" get configmap restore-marker \
  -o jsonpath='{.data.value}' 2>/dev/null || true)
check_eq "ConfigMap cka-a06/restore-marker exists with value=42" "$marker" "42"

etcd_ready=$(kubectl -n kube-system get pods -l component=etcd \
  -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "etcd static Pod is Ready" "$etcd_ready" "True"

apiserver_ready=$(kubectl -n kube-system get pods -l component=kube-apiserver \
  -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "kube-apiserver static Pod is Ready" "$apiserver_ready" "True"

if kubectl get --raw=/readyz --request-timeout=10s >/dev/null 2>&1; then
  pass "The Kubernetes API answers /readyz"
else
  fail "The Kubernetes API answers /readyz" "/readyz returns ok" "request failed"
fi

summary
