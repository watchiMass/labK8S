#!/usr/bin/env bash
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

check "Argo CD server Deployment rolls out" \
  kubectl rollout status deployment/argocd-server -n argocd --timeout=300s

# Give Argo CD time to reconcile before asserting the Application state.
for _ in {1..120}; do
  status="$(kubectl get application guestbook -n argocd \
    -o jsonpath='{.status.sync.status}/{.status.health.status}' 2>/dev/null || true)"
  [[ "$status" == "Synced/Healthy" ]] && break
  sleep 2
done

value=$(kubectl get application guestbook -n argocd -o jsonpath='{.status.sync.status}' 2>/dev/null || true)
check_eq "Application guestbook is Synced" "$value" "Synced"

value=$(kubectl get application guestbook -n argocd -o jsonpath='{.status.health.status}' 2>/dev/null || true)
check_eq "Application guestbook is Healthy" "$value" "Healthy"

value=$(kubectl get application guestbook -n argocd -o json 2>/dev/null \
  | python3 -c 'import json,sys; a=json.load(sys.stdin); print("true" if a["spec"].get("syncPolicy",{}).get("automated") else "false")' \
    2>/dev/null || true)
check_eq "Application guestbook enables automated sync" "$value" "true"

value=$(kubectl get application guestbook -n argocd \
  -o jsonpath='{.spec.syncPolicy.syncOptions[*]}' 2>/dev/null || true)
check_contains "Application guestbook sets syncOption CreateNamespace=true" " $value " " CreateNamespace=true "

check "Deployment guestbook-ui rolls out in argocd-demo" \
  kubectl rollout status deployment/guestbook-ui -n argocd-demo --timeout=180s

summary
