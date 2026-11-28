#!/usr/bin/env bash
set -euo pipefail
kubectl cluster-info >/dev/null
echo "This lab uses the cluster as-is: the CNI must enforce NetworkPolicy (Cilium/Calico)."
