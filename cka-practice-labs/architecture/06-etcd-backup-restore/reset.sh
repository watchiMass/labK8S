#!/usr/bin/env bash
# Restores the environment after the "etcd snapshot and restore" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_root_or_sudo
need_cmd kubectl

NS=cka-a06
MANIFEST_DIR="$SCRIPT_DIR/manifests"
ETCD_MANIFEST=/etc/kubernetes/manifests/etcd.yaml
APISERVER_MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP_ETCD="$MANIFEST_DIR/etcd.yaml"
BACKUP_APISERVER="$MANIFEST_DIR/kube-apiserver.yaml"
SNAPSHOT="$SCRIPT_DIR/etcd-backup.db"

api_ready() {
  kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1
}

etcd_port_open() {
  (exec 3<>/dev/tcp/127.0.0.1/2379) 2>/dev/null
}

etcd_port_closed() {
  ! etcd_port_open
}

TMP_DIR="$(mktemp -d)"
cleanup() {
  $SUDO rm -rf "$TMP_DIR"
}
trap cleanup EXIT

# Stop the control plane by moving the static Pod manifests out of the watched
# directory. The apiserver goes first so no writes reach etcd while it stops.
info "Stopping the kube-apiserver and etcd static Pods..."
if [[ -f "$APISERVER_MANIFEST" ]]; then
  $SUDO mv "$APISERVER_MANIFEST" "$TMP_DIR/kube-apiserver.yaml"
fi
if [[ -f "$ETCD_MANIFEST" ]]; then
  $SUDO mv "$ETCD_MANIFEST" "$TMP_DIR/etcd.yaml"
fi

# Make sure etcd has really exited before touching its restore data directory.
info "Waiting for etcd to stop..."
wait_until 60 etcd_port_closed || warn "etcd still listens on 127.0.0.1:2379."
sleep 5

# Prefer the pristine backups. Fall back to the manifests we just moved so the
# reset also works when setup.sh never ran.
etcd_source=""
if [[ -s "$BACKUP_ETCD" ]]; then
  etcd_source="$BACKUP_ETCD"
elif [[ -s "$TMP_DIR/etcd.yaml" ]]; then
  etcd_source="$TMP_DIR/etcd.yaml"
fi

apiserver_source=""
if [[ -s "$BACKUP_APISERVER" ]]; then
  apiserver_source="$BACKUP_APISERVER"
elif [[ -s "$TMP_DIR/kube-apiserver.yaml" ]]; then
  apiserver_source="$TMP_DIR/kube-apiserver.yaml"
fi

$SUDO rm -rf /var/lib/etcd-restore

# Put etcd back on its original data directory and start it first. Normalise
# the content in a temporary file before it reaches the watched directory.
if [[ -n "$etcd_source" ]]; then
  info "Restoring etcd on /var/lib/etcd..."
  $SUDO cp "$etcd_source" "$TMP_DIR/etcd.normalized.yaml"
  $SUDO sed -i 's#/var/lib/etcd-restore#/var/lib/etcd#g' "$TMP_DIR/etcd.normalized.yaml"
  $SUDO install -m 0600 -o root -g root "$TMP_DIR/etcd.normalized.yaml" "$ETCD_MANIFEST"
else
  warn "No etcd manifest or backup is available; etcd cannot be restarted."
fi

info "Waiting for etcd to listen on 127.0.0.1:2379..."
if [[ -n "$etcd_source" ]]; then
  wait_until 60 etcd_port_open || warn "etcd did not open port 2379 within 60 s."
  sleep 5
fi

# The apiserver only starts once etcd is listening.
if [[ -n "$apiserver_source" ]]; then
  info "Restoring and starting kube-apiserver..."
  $SUDO install -m 0600 -o root -g root "$apiserver_source" "$APISERVER_MANIFEST"
else
  warn "No kube-apiserver manifest or backup is available; the API cannot be restarted."
fi

info "Waiting up to 180 s for the Kubernetes API..."
if wait_until 180 api_ready; then
  info "The API is healthy."
  delete_namespaces "$NS"
  $SUDO rm -rf "$MANIFEST_DIR" "$SCRIPT_DIR/etcd-restore"
else
  warn "The API did not become ready; keeping the manifest backups in $MANIFEST_DIR."
fi

$SUDO rm -f "$SNAPSHOT"

info "Reset complete."
