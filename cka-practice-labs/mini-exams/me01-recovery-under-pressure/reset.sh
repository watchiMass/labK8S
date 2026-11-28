#!/usr/bin/env bash
# Restores the environment after the "Recovery under pressure" mini-exam.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
require_kubeadm_control_plane
need_root_or_sudo

NS_NODE=cka-me01-node
NS_SCHED=cka-me01-sched
NS_SVC=cka-me01-svc
NS_RBAC=cka-me01-rbac
NS_STORAGE=cka-me01-storage
NODE_FILE="$SCRIPT_DIR/node.txt"
SCHED_MANIFEST=/etc/kubernetes/manifests/kube-scheduler.yaml
SCHED_BACKUP="$SCRIPT_DIR/kube-scheduler.yaml.bak"
PV=data-pv
DATA_DIR=/mnt/cka-me01-storage

NODE=""
if [[ -f "$NODE_FILE" ]]; then
  NODE=$(cat "$NODE_FILE" 2>/dev/null || true)
fi

if [[ -f "$SCHED_BACKUP" ]]; then
  info "Restoring the kube-scheduler static Pod manifest..."
  $SUDO cp "$SCHED_BACKUP" "$SCHED_MANIFEST" \
    || warn "Could not restore $SCHED_MANIFEST."
  for _ in $(seq 1 60); do
    ready=$(kubectl -n kube-system get pods -l component=kube-scheduler \
      -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
      | grep -c '^True$' || true)
    [[ "${ready:-0}" -ge 1 ]] && break
    sleep 2
  done
else
  warn "No kube-scheduler backup found; skipping the scheduler restore."
fi

if [[ -n "$NODE" ]]; then
  info "Re-enabling kubelet on $NODE..."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
    "sudo systemctl enable --now kubelet" >/dev/null 2>&1 || true
  if kubectl get node "$NODE" >/dev/null 2>&1; then
    for _ in $(seq 1 60); do
      ready=$(kubectl get node "$NODE" \
        -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
      [[ "$ready" == "True" ]] && break
      sleep 2
    done
  fi
else
  warn "node.txt not found; skipping the kubelet restore."
fi

info "Uncordoning all nodes..."
for node in $(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null); do
  kubectl uncordon "$node" >/dev/null 2>&1 || true
done

info "Deleting the five namespaces..."
# Remove PVC protection finalizers first: a Pending PVC whose consumer was
# force-deleted can otherwise keep its namespace Terminating for many minutes.
for ns in "$NS_NODE" "$NS_SCHED" "$NS_SVC" "$NS_RBAC" "$NS_STORAGE"; do
  while IFS= read -r pvc; do
    [[ -n "$pvc" ]] || continue
    kubectl -n "$ns" patch "$pvc" --type=merge \
      -p '{"metadata":{"finalizers":[]}}' >/dev/null 2>&1 || true
  done < <(kubectl -n "$ns" get pvc -o name 2>/dev/null || true)
done
kubectl delete namespace "$NS_NODE" "$NS_SCHED" "$NS_SVC" "$NS_RBAC" "$NS_STORAGE" \
  --ignore-not-found --wait=true --timeout=240s >/dev/null 2>&1 || true

info "Deleting PersistentVolume $PV..."
kubectl delete pv "$PV" --ignore-not-found --wait=true --timeout=120s >/dev/null 2>&1 || true

if [[ -n "$NODE" ]]; then
  info "Removing $DATA_DIR on $NODE..."
  if [[ "$NODE" == "$(hostname)" || "$NODE" == "$(hostname -s 2>/dev/null || true)" ]]; then
    $SUDO rm -rf "$DATA_DIR" || true
  else
    ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
      "sudo rm -rf '$DATA_DIR'" >/dev/null 2>&1 || true
  fi
fi

rm -f "$SCHED_BACKUP" "$NODE_FILE" "$SCRIPT_DIR/clusterip.txt"

info "Reset complete."
