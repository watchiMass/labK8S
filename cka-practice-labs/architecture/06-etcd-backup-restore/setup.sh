#!/usr/bin/env bash
# Prepares the scenario for the "etcd snapshot and restore" exercise.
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

ensure_workdir "$MANIFEST_DIR"

# Keep pristine copies across re-runs. A backup is never overwritten with a
# manifest that a previous attempt may have modified.
if [[ ! -s "$BACKUP_ETCD" ]]; then
  [[ -f "$ETCD_MANIFEST" ]] \
    || die "Cannot find $ETCD_MANIFEST and no etcd manifest backup exists."
  info "Backing up $ETCD_MANIFEST..."
  $SUDO cp -p "$ETCD_MANIFEST" "$BACKUP_ETCD"
  $SUDO chmod 0644 "$BACKUP_ETCD"
fi

if [[ ! -s "$BACKUP_APISERVER" ]]; then
  [[ -f "$APISERVER_MANIFEST" ]] \
    || die "Cannot find $APISERVER_MANIFEST and no kube-apiserver manifest backup exists."
  info "Backing up $APISERVER_MANIFEST..."
  $SUDO cp -p "$APISERVER_MANIFEST" "$BACKUP_APISERVER"
  $SUDO chmod 0644 "$BACKUP_APISERVER"
fi

# A previous run or a partial solution may have left modified or missing
# manifests. Put the pristine versions back so the scenario always starts from
# a healthy control plane using /var/lib/etcd. Do not rewrite an identical file:
# the kubelet does not need to restart a healthy static Pod.
restore_manifest() {
  local backup="$1" live="$2"
  if [[ -f "$live" ]] && $SUDO cmp -s "$backup" "$live"; then
    return 0
  fi
  $SUDO install -m 0600 -o root -g root "$backup" "$live"
}

# Normalise the backup itself so the manifest is correct before it appears in
# the kubelet's watched directory.
if $SUDO grep -q '/var/lib/etcd-restore' "$BACKUP_ETCD"; then
  $SUDO sed -i 's#/var/lib/etcd-restore#/var/lib/etcd#g' "$BACKUP_ETCD"
fi

info "Restoring the pristine control-plane static Pod manifests..."
restore_manifest "$BACKUP_ETCD" "$ETCD_MANIFEST"
restore_manifest "$BACKUP_APISERVER" "$APISERVER_MANIFEST"

info "Waiting for the Kubernetes API to become healthy (up to 180 s)..."
wait_until 180 api_ready \
  || die "The API did not become ready after restoring the static Pod manifests."

kubectl -n kube-system wait --for=condition=Ready pod -l component=etcd --timeout=120s >/dev/null \
  || die "The etcd static Pod is not Ready after restoring the manifests."
kubectl -n kube-system wait --for=condition=Ready pod -l component=kube-apiserver --timeout=120s >/dev/null \
  || die "The kube-apiserver static Pod is not Ready after restoring the manifests."

# Local leftovers from a previous restore attempt can go. The system restore
# directory /var/lib/etcd-restore is left untouched here: it is only removed by
# reset.sh once etcd has been stopped, to avoid deleting a data directory that
# a still-terminating etcd process could be using.
$SUDO rm -rf "$SCRIPT_DIR/etcd-restore"

if [[ -e "$SNAPSHOT" ]]; then
  info "Removing the snapshot from a previous run..."
  $SUDO rm -f "$SNAPSHOT"
fi

ensure_etcd_tools

need_kubectl

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null
kubectl -n "$NS" create configmap restore-marker --from-literal=value=42 >/dev/null

marker=$(kubectl -n "$NS" get configmap restore-marker \
  -o jsonpath='{.data.value}' 2>/dev/null || true)
[[ "$marker" == "42" ]] || die "ConfigMap restore-marker was not created correctly."

info "etcd client tools: $ETCDCTL"
info "etcdutl: $ETCDUTL"
info "Scenario ready. Namespace $NS contains ConfigMap restore-marker (value=42)."
info "Write the snapshot to $SNAPSHOT."
