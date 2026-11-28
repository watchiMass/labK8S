#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

kubectl cluster-info >/dev/null

if kubectl get namespace exercise-32 >/dev/null 2>&1; then
  echo "Namespace exercise-32 already exists; setup.sh refuses to reuse its resources." >&2
  exit 1
fi

k create namespace exercise-32
k create deployment payments --image=nginx:1.28 --replicas=2 -n exercise-32
k expose deployment payments --name=payments --port=80 --target-port=80 -n exercise-32
k patch service payments -n exercise-32 --type=merge \
  -p '{"spec":{"selector":{"app":"payment"}}}'
k run netcheck -n exercise-32 --image=busybox:1.36 --restart=Never \
  --command -- sleep 3600
k rollout status deployment/payments -n exercise-32 --timeout=90s
k wait pod/netcheck -n exercise-32 --for=condition=Ready --timeout=90s
