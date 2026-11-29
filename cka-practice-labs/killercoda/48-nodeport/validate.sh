#!/usr/bin/env bash
# Validates the "NodePort" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=relative

check_eq "Service nodeport-service is of type NodePort" \
  "$(kubectl -n "$NS" get service nodeport-service -o jsonpath='{.spec.type}' 2>/dev/null || true)" \
  "NodePort"

check_eq "Service nodeport-service exposes port 80" \
  "$(kubectl -n "$NS" get service nodeport-service \
    -o jsonpath='{.spec.ports[?(@.port==80)].port}' 2>/dev/null || true)" \
  "80"

check_eq "Service nodeport-service targets port 80" \
  "$(kubectl -n "$NS" get service nodeport-service \
    -o jsonpath='{.spec.ports[?(@.port==80)].targetPort}' 2>/dev/null || true)" \
  "80"

check_eq "Service nodeport-service uses nodePort 30080" \
  "$(kubectl -n "$NS" get service nodeport-service \
    -o jsonpath='{.spec.ports[?(@.port==80)].nodePort}' 2>/dev/null || true)" \
  "30080"

check_eq "Service nodeport-service uses TCP protocol" \
  "$(kubectl -n "$NS" get service nodeport-service \
    -o jsonpath='{.spec.ports[?(@.port==80)].protocol}' 2>/dev/null || true)" \
  "TCP"

check_eq "Deployment nodeport-deployment names container port 80 http" \
  "$(kubectl -n "$NS" get deployment nodeport-deployment \
    -o jsonpath='{.spec.template.spec.containers[*].ports[?(@.name=="http")].name}' 2>/dev/null || true)" \
  "http"

check_eq "Deployment nodeport-deployment exposes container port 80" \
  "$(kubectl -n "$NS" get deployment nodeport-deployment \
    -o jsonpath='{.spec.template.spec.containers[*].ports[?(@.name=="http")].containerPort}' \
    2>/dev/null || true)" \
  "80"

check_eq "Deployment nodeport-deployment uses TCP for the http port" \
  "$(kubectl -n "$NS" get deployment nodeport-deployment \
    -o jsonpath='{.spec.template.spec.containers[*].ports[?(@.name=="http")].protocol}' \
    2>/dev/null || true)" \
  "TCP"

summary
