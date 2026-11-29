#!/usr/bin/env bash
# Validates the "MariaDB Persistent Volume" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=mariadb

access_modes=$(kubectl -n "$NS" get pvc mariadb -o jsonpath='{.spec.accessModes[*]}' 2>/dev/null || true)
check_eq "PVC mariadb uses access mode ReadWriteOnce" "$access_modes" "ReadWriteOnce"

storage=$(kubectl -n "$NS" get pvc mariadb -o jsonpath='{.spec.resources.requests.storage}' 2>/dev/null || true)
check_eq "PVC mariadb requests 250Mi of storage" "$storage" "250Mi"

phase=$(kubectl -n "$NS" get pvc mariadb -o jsonpath='{.status.phase}' 2>/dev/null || true)
check_eq "PVC mariadb is Bound" "$phase" "Bound"

check "Deployment mariadb rolls out successfully" \
  kubectl -n "$NS" rollout status deployment/mariadb --timeout=120s

claim=$(kubectl -n "$NS" get deployment mariadb \
  -o jsonpath='{.spec.template.spec.volumes[?(@.name=="mariadb-storage")].persistentVolumeClaim.claimName}' \
  2>/dev/null || true)
check_eq "Deployment mariadb uses the mariadb PVC for the mariadb-storage volume" "$claim" "mariadb"

summary
