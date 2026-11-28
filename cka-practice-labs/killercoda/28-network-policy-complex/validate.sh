#!/usr/bin/env bash
set -euo pipefail

for namespace in frontend backend database; do
  kubectl get pods -n "$namespace" -o json | python3 -c 'import json,sys; p=json.load(sys.stdin)["items"]; assert p and all(x.get("status",{}).get("phase")=="Running" for x in p)'
  kubectl exec -n "$namespace" "deployment/$namespace" -- \
    nslookup kubernetes.default.svc.cluster.local >/dev/null
done

kubectl exec -n frontend deployment/frontend -- \
  wget -qO- -T 5 http://backend-svc.backend.svc.cluster.local:8080 | grep -Fx backend

# BusyBox nc has no -z option: send a Redis PING followed by QUIT and look for PONG.
redis_ping() {
  local namespace="$1" output
  output="$(kubectl exec -n "$namespace" "deployment/$namespace" -- \
    sh -c 'printf "PING\r\nQUIT\r\n" | timeout 5 nc -w 3 database-svc.database.svc.cluster.local 6379' \
    2>/dev/null || true)"
  grep -q 'PONG' <<< "$output"
}

if ! redis_ping backend; then
  echo "The backend cannot reach the Redis database." >&2
  exit 1
fi

if redis_ping frontend; then
  echo "The frontend reached the database; this traffic must be blocked." >&2
  exit 1
fi
if kubectl exec -n backend deployment/backend -- \
  wget -qO- -T 3 http://frontend-svc.frontend.svc.cluster.local:8080 >/dev/null; then
  echo "The backend reached the frontend; this traffic must be blocked." >&2
  exit 1
fi

echo "Allowed flows, blocked flows, and DNS verified."
