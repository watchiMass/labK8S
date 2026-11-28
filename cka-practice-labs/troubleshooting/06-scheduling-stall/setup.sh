#!/usr/bin/env bash
# Prepares the scenario for the "Scheduling stall" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
require_kubeadm_control_plane
need_root_or_sudo

NS=cka-t06
MANIFEST=/etc/kubernetes/manifests/kube-scheduler.yaml
BACKUP="$SCRIPT_DIR/kube-scheduler.yaml.orig"

wait_scheduler_ready() {
  local timeout="$1"
  local end=$((SECONDS + timeout))
  local statuses
  while (( SECONDS < end )); do
    statuses=$(kubectl -n kube-system get pods -l component=kube-scheduler \
      -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null || true)
    if grep -q '^True$' <<<"$statuses"; then
      return 0
    fi
    sleep 2
  done
  return 1
}

wait_scheduler_unready() {
  local timeout="$1"
  local end=$((SECONDS + timeout))
  local statuses
  while (( SECONDS < end )); do
    statuses=$(kubectl -n kube-system get pods -l component=kube-scheduler \
      -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null || true)
    if [[ -n "$statuses" ]] && ! grep -q '^True$' <<<"$statuses"; then
      return 0
    fi
    sleep 2
  done
  return 1
}

if [[ -f "$BACKUP" ]]; then
  info "Restoring the previous kube-scheduler manifest..."
  $SUDO cp "$BACKUP" "$MANIFEST"
  if wait_scheduler_ready 120; then
    info "kube-scheduler is Ready again."
  else
    warn "kube-scheduler did not become Ready within 120 s after restoring the manifest."
  fi
fi

info "Resetting namespace $NS..."
delete_namespaces "$NS"

info "Backing up the pristine kube-scheduler manifest..."
$SUDO cp "$MANIFEST" "$BACKUP"
$SUDO chown "$(id -u):$(id -g)" "$BACKUP"

if ! $SUDO grep -q -- '--kubeconfig=/etc/kubernetes/scheduler.conf' "$MANIFEST"; then
  die "Flag --kubeconfig=/etc/kubernetes/scheduler.conf was not found in $MANIFEST."
fi

info "Injecting the scheduling fault..."
$SUDO sed -i \
  's#--kubeconfig=/etc/kubernetes/scheduler.conf#--kubeconfig=/etc/kubernetes/scheduler.conf.broken#' \
  "$MANIFEST"

if ! $SUDO grep -q -- '--kubeconfig=/etc/kubernetes/scheduler.conf.broken' "$MANIFEST"; then
  die "Could not update the kube-scheduler kubeconfig flag."
fi

info "Waiting for kube-scheduler to stop being Ready..."
wait_scheduler_unready 120 \
  || warn "kube-scheduler still reports Ready; the fault may not be visible yet."

kubectl create namespace "$NS" >/dev/null

info "Creating Deployment $NS/pending-app..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: pending-app
  namespace: cka-t06
  labels:
    app: pending-app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: pending-app
  template:
    metadata:
      labels:
        app: pending-app
    spec:
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
      containers:
        - name: app
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML

info "Waiting for the pending-app Pod to remain Pending..."
deadline=$((SECONDS + 90))
phase=""
while (( SECONDS < deadline )); do
  phase=$(kubectl -n "$NS" get pods -l app=pending-app \
    -o jsonpath='{.items[0].status.phase}' 2>/dev/null || true)
  if [[ "$phase" == "Pending" ]]; then
    break
  fi
  sleep 2
done
if [[ "$phase" != "Pending" ]]; then
  die "The pending-app Pod did not reach the Pending state (phase='${phase:-unknown}')."
fi

info "Scenario ready. Deployment $NS/pending-app is stuck in Pending."
info "Diagnose scheduling from the control-plane node."
