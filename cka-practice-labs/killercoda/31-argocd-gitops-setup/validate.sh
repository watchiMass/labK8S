#!/usr/bin/env bash
set -euo pipefail

kubectl rollout status deployment/argocd-server -n argocd --timeout=300s

# Give Argo CD time to reconcile before asserting the Application state.
for _ in {1..120}; do
  status="$(kubectl get application guestbook -n argocd \
    -o jsonpath='{.status.sync.status}/{.status.health.status}' 2>/dev/null || true)"
  [[ "$status" == "Synced/Healthy" ]] && break
  sleep 2
done

kubectl get application guestbook -n argocd -o json | python3 -c '
import json, sys
a = json.load(sys.stdin)
assert a["status"]["sync"]["status"] == "Synced", a["status"]["sync"]
assert a["status"]["health"]["status"] == "Healthy", a["status"]["health"]
policy = a["spec"].get("syncPolicy", {})
assert policy.get("automated"), policy
assert "CreateNamespace=true" in policy.get("syncOptions", []), policy.get("syncOptions")
'
kubectl rollout status deployment/guestbook-ui -n argocd-demo --timeout=180s
echo "Argo CD Application synced and healthy, with automated sync and namespace creation."
