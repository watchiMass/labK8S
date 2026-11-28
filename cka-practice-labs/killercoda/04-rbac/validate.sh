#!/usr/bin/env bash
set -euo pipefail

SA="system:serviceaccount:exercise-04:dev-sa"

expect_yes() {
  local desc="$1"
  shift
  if ! kubectl auth can-i "$@" --as="$SA" >/dev/null 2>&1; then
    echo "FAILED: expected 'yes' - $desc" >&2
    exit 1
  fi
  echo "OK (yes): $desc"
}

expect_no() {
  local desc="$1"
  shift
  if kubectl auth can-i "$@" --as="$SA" >/dev/null 2>&1; then
    echo "FAILED: expected 'no' - $desc" >&2
    exit 1
  fi
  echo "OK (no): $desc"
}

expect_yes "list pods in exercise-04" list pods -n exercise-04
expect_no "list pods in default" list pods -n default
expect_yes "list nodes via the ClusterRoleBinding" list nodes
expect_no "delete services in exercise-04" delete services -n exercise-04
expect_no "delete deployments in exercise-04" delete deployments -n exercise-04

kubectl auth can-i --list --as="$SA" -n exercise-04 >/dev/null
echo "All RBAC checks passed."
