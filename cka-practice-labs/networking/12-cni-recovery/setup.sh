#!/usr/bin/env bash
# Prepares the scenario for the "CNI recovery" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
require_kubeadm_control_plane

NS=cka-n12

CILIUM_BIN="${CILIUM_BIN:-$(command -v cilium 2>/dev/null || true)}"
if [[ -z "$CILIUM_BIN" && -x /usr/local/bin/cilium ]]; then
  CILIUM_BIN=/usr/local/bin/cilium
fi
[[ -n "$CILIUM_BIN" ]] \
  || die "Cilium CLI not found. Install it at /usr/local/bin/cilium."

node_count=$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')
[[ "$node_count" -eq 3 ]] \
  || die "This exercise needs the 3-node Vagrant lab (found $node_count node(s))."

patch_cilium_tolerations() {
  local ds
  for ds in cilium cilium-envoy; do
    kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1 || continue
    kubectl -n kube-system patch daemonset "$ds" --type=merge \
      -p '{"spec":{"template":{"spec":{"tolerations":[{"operator":"Exists"}]}}}}' \
      >/dev/null 2>&1 || true
  done
}

ensure_cilium() {
  if kubectl -n kube-system get daemonset cilium >/dev/null 2>&1; then
    kubectl -n kube-system rollout status daemonset/cilium --timeout=300s \
      >/dev/null 2>&1 || true
    return 0
  fi
  info "Cilium is missing; reinstalling it before preparing the scenario..."
  if ! "$CILIUM_BIN" install --set ipam.mode=kubernetes >/dev/null 2>&1; then
    "$CILIUM_BIN" upgrade --set ipam.mode=kubernetes >/dev/null \
      || die "cilium install/upgrade failed."
  fi
  patch_cilium_tolerations
  kubectl -n kube-system rollout status daemonset/cilium --timeout=300s >/dev/null \
    || die "The Cilium DaemonSet did not become ready."
}

ensure_cilium

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Creating the probe Deployment..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: probe
  namespace: cka-n12
  labels:
    app: probe
spec:
  replicas: 2
  selector:
    matchLabels:
      app: probe
  template:
    metadata:
      labels:
        app: probe
    spec:
      topologySpreadConstraints:
        - maxSkew: 1
          topologyKey: kubernetes.io/hostname
          whenUnsatisfiable: DoNotSchedule
          labelSelector:
            matchLabels:
              app: probe
      containers:
        - name: probe
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the probe Deployment to become ready before the outage..."
wait_deployment "$NS" probe 240 \
  || die "Deployment probe did not become ready. Check image pulls with: kubectl -n $NS get pods"

info "Removing the Cilium agents and their configuration..."
kubectl -n kube-system delete daemonset cilium cilium-envoy \
  --ignore-not-found --wait=true >/dev/null 2>&1 || true
kubectl -n kube-system delete configmap cilium-config \
  --ignore-not-found >/dev/null 2>&1 || true

# Recreate the probe Pods so that the missing CNI is immediately observable:
# the Deployment keeps its Pods otherwise, and existing Pods keep their network.
info "Recreating the probe Pods to expose the missing CNI..."
kubectl -n "$NS" delete pods -l app=probe --wait=false >/dev/null 2>&1 || true

stuck=0
for _ in $(seq 1 75); do
  total=$(kubectl -n "$NS" get pods -l app=probe --no-headers 2>/dev/null \
    | wc -l | tr -d ' ')
  ready=$(kubectl -n "$NS" get pods -l app=probe \
    -o jsonpath='{range .items[*]}{range .status.containerStatuses[*]}{.ready}{"\n"}{end}{end}' 2>/dev/null \
    | grep -c '^true$' || true)
  if [[ "${total:-0}" -ge 1 && "${ready:-0}" -lt 2 ]]; then
    stuck=1
    break
  fi
  sleep 2
done

if [[ "$stuck" -eq 1 ]]; then
  info "Confirmed: the probe Pods cannot start while the CNI is down."
else
  warn "The probe Pods are still Ready; check the Cilium removal manually."
fi

info "Scenario ready. The cluster CNI must be restored."
