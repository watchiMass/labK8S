#!/usr/bin/env bash
# Restores the environment after the "Certificate lifecycle" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_root_or_sudo

PKI=/etc/kubernetes/pki
MANIFESTS=/etc/kubernetes/manifests
BACKUP_DIR="$SCRIPT_DIR/pki"
CA_FILE="$SCRIPT_DIR/ca.sha256"

APISERVER_CRT="$PKI/apiserver.crt"
APISERVER_KEY="$PKI/apiserver.key"
ETCD_CRT="$PKI/etcd/server.crt"
ETCD_KEY="$PKI/etcd/server.key"

APISERVER_MANIFEST="$MANIFESTS/kube-apiserver.yaml"
ETCD_MANIFEST="$MANIFESTS/etcd.yaml"
APISERVER_STASH="/etc/kubernetes/.kube-apiserver.yaml.cka"
ETCD_STASH="/etc/kubernetes/.etcd.yaml.cka"

# Recover manifests left stashed by an interrupted setup/restart.
if [[ -f "$ETCD_STASH" && ! -f "$ETCD_MANIFEST" ]]; then
  $SUDO mv "$ETCD_STASH" "$ETCD_MANIFEST"
fi
if [[ -f "$APISERVER_STASH" && ! -f "$APISERVER_MANIFEST" ]]; then
  $SUDO mv "$APISERVER_STASH" "$APISERVER_MANIFEST"
fi

restored=0
if [[ -d "$BACKUP_DIR" ]]; then
  info "Restoring the original control-plane certificates..."
  if [[ -f "$BACKUP_DIR/apiserver.crt" ]]; then
    $SUDO cp "$BACKUP_DIR/apiserver.crt" "$APISERVER_CRT"
    restored=1
  fi
  if [[ -f "$BACKUP_DIR/apiserver.key" ]]; then
    $SUDO cp "$BACKUP_DIR/apiserver.key" "$APISERVER_KEY"
    restored=1
  fi
  if [[ -f "$BACKUP_DIR/etcd/server.crt" ]]; then
    $SUDO cp "$BACKUP_DIR/etcd/server.crt" "$ETCD_CRT"
    restored=1
  fi
  if [[ -f "$BACKUP_DIR/etcd/server.key" ]]; then
    $SUDO cp "$BACKUP_DIR/etcd/server.key" "$ETCD_KEY"
    restored=1
  fi
fi

if [[ "$restored" -eq 1 ]]; then
  info "Restarting the kube-apiserver and etcd static Pods..."
  if [[ -f "$APISERVER_MANIFEST" && -f "$ETCD_MANIFEST" ]]; then
    $SUDO mv "$ETCD_MANIFEST" "$ETCD_STASH"
    $SUDO mv "$APISERVER_MANIFEST" "$APISERVER_STASH"
    sleep 5
    $SUDO mv "$ETCD_STASH" "$ETCD_MANIFEST"
    sleep 3
    $SUDO mv "$APISERVER_STASH" "$APISERVER_MANIFEST"
  fi

  if command -v kubectl >/dev/null 2>&1; then
    info "Waiting for the API to become ready..."
    end=$((SECONDS + 180))
    while (( SECONDS < end )); do
      if kubectl get --raw=/readyz >/dev/null 2>&1; then
        break
      fi
      sleep 2
    done
  fi
fi

$SUDO rm -rf "$BACKUP_DIR"
rm -f "$CA_FILE"
info "Reset complete."
