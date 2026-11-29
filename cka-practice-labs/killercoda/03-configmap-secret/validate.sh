#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=exercise-03

value=$(kubectl get configmap app-config -n "$NS" -o jsonpath='{.data.APP_MODE}' 2>/dev/null || true)
check_eq "ConfigMap app-config sets APP_MODE=production" "$value" "production"

value=$(kubectl get configmap app-config -n "$NS" -o jsonpath='{.data.LOG_LEVEL}' 2>/dev/null || true)
check_eq "ConfigMap app-config sets LOG_LEVEL=debug" "$value" "debug"

value=$(kubectl get secret db-creds -n "$NS" -o jsonpath='{.data.DB_USER}' 2>/dev/null | base64 -d 2>/dev/null || true)
check_eq "Secret db-creds sets DB_USER=admin" "$value" "admin"

value=$(kubectl get secret db-creds -n "$NS" -o jsonpath='{.data.DB_PASS}' 2>/dev/null | base64 -d 2>/dev/null || true)
check_eq "Secret db-creds sets DB_PASS=s3cretP@ss" "$value" "s3cretP@ss"

value=$(kubectl exec app -n "$NS" -- printenv APP_MODE 2>/dev/null || true)
check_eq "Pod app exposes env APP_MODE=production" "$value" "production"

value=$(kubectl exec app -n "$NS" -- printenv LOG_LEVEL 2>/dev/null || true)
check_eq "Pod app exposes env LOG_LEVEL=debug" "$value" "debug"

value=$(kubectl exec app -n "$NS" -- printenv DB_USER 2>/dev/null || true)
check_eq "Pod app exposes env DB_USER=admin" "$value" "admin"

value=$(kubectl exec app -n "$NS" -- printenv DB_PASS 2>/dev/null || true)
check_eq "Pod app exposes env DB_PASS=s3cretP@ss" "$value" "s3cretP@ss"

value=$(kubectl exec app -n "$NS" -- cat /etc/config/APP_MODE 2>/dev/null || true)
check_eq "Mounted file /etc/config/APP_MODE contains production" "$value" "production"

value=$(kubectl exec app -n "$NS" -- cat /etc/config/LOG_LEVEL 2>/dev/null || true)
check_eq "Mounted file /etc/config/LOG_LEVEL contains debug" "$value" "debug"

summary
