#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"

need_kubectl
ensure_metrics_server

if ! kubectl get apiservice v1beta1.metrics.k8s.io >/dev/null 2>&1; then
  echo "The metrics.k8s.io API is missing: install metrics-server before this exercise." >&2
  exit 1
fi
if ! kubectl top nodes >/dev/null 2>&1; then
  echo "kubectl top does not respond yet; wait for metrics collection then rerun setup.sh." >&2
  exit 1
fi

echo "metrics-server operational. Start the tasks in README.md."
