#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

kubectl cluster-info >/dev/null

if kubectl get namespace exercise-05 >/dev/null 2>&1; then
  echo "Namespace exercise-05 already exists; setup.sh refuses to reuse its resources." >&2
  exit 1
fi

k create namespace exercise-05
k run frontend -n exercise-05 --image=busybox:1.36 --labels=role=frontend \
  --command -- sleep 3600
k run backend -n exercise-05 --image=nginx:1.27 --labels=role=backend
k run attacker -n exercise-05 --image=busybox:1.36 --labels=role=attacker \
  --command -- sleep 3600
k wait -n exercise-05 --for=condition=Ready pod --all --timeout=120s

BACKEND_IP=$(k get pod backend -n exercise-05 -o jsonpath='{.status.podIP}')
k exec frontend -n exercise-05 -- wget -qO- -T 3 "http://$BACKEND_IP"
