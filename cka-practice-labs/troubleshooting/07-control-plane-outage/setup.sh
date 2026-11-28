#!/usr/bin/env bash
# Prepares the scenario for the "Control-plane outage" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_root_or_sudo
need_cmd timeout

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP="$SCRIPT_DIR/kube-apiserver.yaml.orig"
NS=cka-t07

[[ -f "$MANIFEST" ]] || die "kube-apiserver manifest not found: $MANIFEST"

api_ready() {
  kubectl get --raw=/readyz >/dev/null 2>&1
}

# A previous run may have left the API broken and a pristine backup behind.
# Restore it first so that re-running setup.sh always starts from a healthy API.
if [[ -f "$BACKUP" ]]; then
  info "Found a previous apiserver manifest backup; restoring it first..."
  $SUDO cp "$BACKUP" "$MANIFEST"
  info "Waiting for the API to become ready after restore..."
  wait_until 180 api_ready || die "The API did not recover from the previous backup."
  $SUDO rm -f "$BACKUP"
fi

need_kubectl

info "Resetting namespace $NS..."
delete_namespaces "$NS"

info "Creating the baseline resources before the outage..."
kubectl create namespace "$NS" >/dev/null
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: v1
kind: ConfigMap
metadata:
  name: baseline
  namespace: cka-t07
data:
  state: before-outage
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: probe
  namespace: cka-t07
  labels:
    app: probe
spec:
  replicas: 1
  selector:
    matchLabels:
      app: probe
  template:
    metadata:
      labels:
        app: probe
    spec:
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
      containers:
        - name: probe
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for Deployment probe to become ready (this must happen before the outage)..."
wait_deployment "$NS" probe 180 \
  || die "Deployment probe did not become ready; cannot inject a realistic outage."

info "Backing up the kube-apiserver manifest to $BACKUP..."
$SUDO cp "$MANIFEST" "$BACKUP"
$SUDO chmod 0644 "$BACKUP" 2>/dev/null || true

if ! $SUDO grep -q -- '--etcd-servers=https://127.0.0.1:2379' "$MANIFEST"; then
  die "Expected flag --etcd-servers=https://127.0.0.1:2379 not found in $MANIFEST."
fi

info "Injecting the outage into the kube-apiserver static Pod manifest..."
$SUDO sed -i \
  's#--etcd-servers=https://127.0.0.1:2379#--etcd-servers=https://127.0.0.1:2378#' \
  "$MANIFEST"

info "Waiting for the API to go down..."
sleep 10
api_down=0
for _ in $(seq 1 20); do
  if ! timeout 5 kubectl get --raw=/readyz >/dev/null 2>&1; then
    api_down=1
    break
  fi
  sleep 2
done
if [[ "$api_down" -eq 1 ]]; then
  warn "The Kubernetes API is now unreachable. Restore it to finish the exercise."
else
  warn "The API still answers; the fault may not be fully active yet. Check the kubelet."
fi
info "Scenario ready. Baseline resources are stored in etcd; work in namespace $NS."
