#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
SCENARIO="${SCENARIO:-A}"

case "$SCENARIO" in
  A)
    NODE_NAME="${NODE_NAME:-$(cat "$STATE_DIR/cka-11-worker" 2>/dev/null || true)}"
    if [[ -z "$NODE_NAME" ]]; then
      echo "Specify the worker used: NODE_NAME=<worker> bash reset.sh" >&2
      exit 2
    fi

    ssh -o BatchMode=yes "$NODE_NAME" 'sudo -n systemctl start kubelet'
    kubectl delete pod test-dns --ignore-not-found=true
    rm -f "$STATE_DIR/cka-11-worker"
    ;;
  B)
    BACKUP="$STATE_DIR/cka-11-coredns-corefile"
    [[ -f "$BACKUP" ]] || die "Scenario B backup not found at $BACKUP; no restore was performed."
    need_kubectl
    coredns_set_corefile "$BACKUP"
    rm -f "$BACKUP"
    echo "Scenario B restored: the original CoreDNS Corefile is active."
    ;;
  C)
    BACKUP="$STATE_DIR/cka-11-kube-proxy-config"
    [[ -f "$BACKUP" ]] || die "Scenario C backup not found at $BACKUP; no restore was performed."
    need_kubectl
    PATCH_FILE="$(mktemp)"
    trap 'rm -f "$PATCH_FILE"' EXIT
    {
      printf 'data:\n  config.conf: |\n'
      sed 's/^/    /' "$BACKUP"
    } > "$PATCH_FILE"
    kubectl -n kube-system patch configmap kube-proxy --type=merge --patch-file "$PATCH_FILE" >/dev/null
    kubectl -n kube-system rollout restart daemonset/kube-proxy >/dev/null
    rm -f "$BACKUP"
    echo "Scenario C restored: the original kube-proxy configuration is active."
    ;;
  *)
    die "Unknown scenario '$SCENARIO'. Choose A, B, or C."
    ;;
esac
