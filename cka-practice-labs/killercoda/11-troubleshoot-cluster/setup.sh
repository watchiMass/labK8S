#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

case "${SCENARIO:-A}" in
  A) ;;
  B) exec bash "$SCRIPT_DIR/setup-b.sh" ;;
  C) exec bash "$SCRIPT_DIR/setup-c.sh" ;;
  D) die "Scenario D is inspection-only; no audit-server changes are applied." ;;
  *) die "Unknown scenario '${SCENARIO}'. Choose A, B, or C." ;;
esac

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
echo "Scenario A prepared: worker $NODE (recorded for reset.sh)."
echo "Stop kubelet manually on this worker to begin Scenario A."
