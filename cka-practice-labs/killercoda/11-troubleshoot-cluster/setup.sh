#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"

STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

need_kubectl
node_count="$(kubectl get nodes --no-headers | wc -l)"
if (( node_count < 2 )); then
  echo "Node scenarios require at least one control plane and one worker." >&2
  exit 1
fi

NODE="${NODE_NAME:-$(first_worker)}"
[[ -n "$NODE" ]] || die "No worker node found."
ssh -o BatchMode=yes -o ConnectTimeout=5 "$NODE" 'sudo -n systemctl is-active kubelet' >/dev/null 2>&1 \
  || die "Passwordless SSH or sudo -n is not available for $NODE. Test: ssh $NODE 'sudo -n true'."
printf '%s\n' "$NODE" > "$STATE_DIR/cka-11-worker"

kubectl get nodes -o wide
echo "Scenario A: worker $NODE (recorded for reset.sh)."
echo "Do not stop kubelet on a shared cluster."
