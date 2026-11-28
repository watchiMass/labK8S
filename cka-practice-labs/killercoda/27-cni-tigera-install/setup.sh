#!/usr/bin/env bash
set -euo pipefail

k() { kubectl "$@"; }

kubectl cluster-info >/dev/null
node_count="$(kubectl get nodes --no-headers | wc -l)"
if (( node_count < 2 )); then
  echo "This lab requires a disposable multi-node kubeadm cluster." >&2
  exit 1
fi

if kubectl get pods -A -o json | python3 -c 'import json,sys; names=[p["metadata"]["name"].lower() for p in json.load(sys.stdin)["items"]]; sys.exit(not any(any(x in n for x in ("calico-node","kube-flannel","cilium","weave-net")) for n in names))'; then
  echo "A CNI appears to be installed already. Do not install Calico on top of an existing CNI." >&2
  exit 1
fi

echo "Multi-node cluster without a CNI detected. Read the CIDRs and instructions before installing."
