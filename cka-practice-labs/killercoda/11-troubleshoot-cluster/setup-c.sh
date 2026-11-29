#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
BACKUP="$STATE_DIR/cka-11-kube-proxy-config"
BROKEN_CONFIG="$(mktemp)"
PATCH_FILE="$(mktemp)"
trap 'rm -f "$BROKEN_CONFIG" "$PATCH_FILE"' EXIT

need_kubectl
mkdir -p "$STATE_DIR"
[[ ! -e "$BACKUP" ]] || die "Scenario C backup exists at $BACKUP; run SCENARIO=C bash reset.sh first."

config="$(kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.config\.conf}' 2>/dev/null)" \
  || die "Could not read kube-system/kube-proxy config.conf."
[[ -n "$config" ]] || die "kube-proxy config.conf is empty or missing."
grep -Eq '^[[:space:]]*mode:' <<<"$config" \
  || die "No mode field found in kube-proxy config.conf; refusing to alter an unexpected configuration."

printf '%s\n' "$config" > "$BACKUP"
sed -E 's/^([[:space:]]*mode:).*/\1 "invalid"/' "$BACKUP" > "$BROKEN_CONFIG"
{
  printf 'data:\n  config.conf: |\n'
  sed 's/^/    /' "$BROKEN_CONFIG"
} > "$PATCH_FILE"

kubectl -n kube-system patch configmap kube-proxy --type=merge --patch-file "$PATCH_FILE" >/dev/null \
  || die "Could not patch the kube-proxy ConfigMap."
kubectl -n kube-system rollout restart daemonset/kube-proxy >/dev/null

echo "Scenario C applied: kube-proxy has an invalid mode in its configuration."
echo "Restore it with: SCENARIO=C bash \"$SCRIPT_DIR/reset.sh\""
