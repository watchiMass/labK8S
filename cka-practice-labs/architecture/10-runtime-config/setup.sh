#!/usr/bin/env bash
# Prepares the scenario for the "Worker runtime recovery" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
require_kubeadm_control_plane
need_cmd ssh "SSH access from the control-plane node is required for this exercise."

NS=cka-a10
NODE_FILE="$SCRIPT_DIR/node.txt"
BACKUP_CONTAINERD="$SCRIPT_DIR/containerd-config.toml.orig"
BACKUP_KUBELET="$SCRIPT_DIR/kubelet-config.yaml.orig"
BACKUP_INSTANCE_CONFIG="$SCRIPT_DIR/instance-config.yaml.orig"
BACKUP_KUBEADM_FLAGS="$SCRIPT_DIR/kubeadm-flags.env.orig"

node_is_control_plane() {
  kubectl get node "$1" --no-headers --show-labels 2>/dev/null \
    | grep -q 'node-role.kubernetes.io/control-plane'
}

NODE=""
if [[ -s "$NODE_FILE" ]]; then
  NODE="$(head -n1 "$NODE_FILE")"
fi
if [[ -z "$NODE" ]] || ! kubectl get node "$NODE" >/dev/null 2>&1 \
  || node_is_control_plane "$NODE"; then
  NODE="$(record_worker "$NODE_FILE")" \
    || die "No worker node found; this exercise needs the 3-node Vagrant lab."
fi
info "Selected worker: $NODE"

ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" true >/dev/null 2>&1 \
  || die "Cannot SSH to $NODE. Run this exercise from the kubeadm control-plane node with worker SSH access."
ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" "sudo -n true" >/dev/null 2>&1 \
  || die "Passwordless sudo is required on $NODE."

node_ready() {
  [[ "$(kubectl get node "$NODE" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
}

node_not_ready() {
  ! node_ready
}

read_remote() {
  local node="$1" src="$2" dst="$3" tmp
  tmp="$(mktemp)"
  if ! ssh -o BatchMode=yes "$node" "sudo cat '$src'" > "$tmp"; then
    rm -f "$tmp"
    die "Could not read $src on $node."
  fi
  if [[ ! -s "$tmp" ]]; then
    rm -f "$tmp"
    die "$src on $node is empty; cannot create a backup."
  fi
  mv "$tmp" "$dst"
  chmod 0644 "$dst" 2>/dev/null || true
}

write_remote() {
  local node="$1" dst="$2" src="$3"
  [[ -f "$src" ]] || return 0
  if ! ssh -o BatchMode=yes "$node" "sudo tee '$dst' >/dev/null" < "$src"; then
    die "Could not restore $dst on $node."
  fi
}

restart_runtime() {
  local node="$1"
  if ! ssh -o BatchMode=yes "$node" "sudo systemctl restart containerd" >/dev/null 2>&1; then
    warn "containerd restart on $node returned a non-zero status."
  fi
  if ! ssh -o BatchMode=yes "$node" "sudo systemctl restart kubelet" >/dev/null 2>&1; then
    warn "kubelet restart on $node returned a non-zero status."
  fi
}

restore_from_backups() {
  write_remote "$NODE" /var/lib/kubelet/config.yaml "$BACKUP_KUBELET"
  write_remote "$NODE" /var/lib/kubelet/instance-config.yaml "$BACKUP_INSTANCE_CONFIG"
  write_remote "$NODE" /var/lib/kubelet/kubeadm-flags.env "$BACKUP_KUBEADM_FLAGS"
  write_remote "$NODE" /etc/containerd/config.toml "$BACKUP_CONTAINERD"
  restart_runtime "$NODE"
  info "Waiting up to 180s for $NODE to become Ready after the restore..."
  wait_until 180 node_ready || warn "Node $NODE is still NotReady after restoring the backups."
}

# A previous run may have left the fault in place. Restore the backups first so
# that re-running setup.sh always starts from a healthy worker.
if [[ -f "$BACKUP_CONTAINERD" || -f "$BACKUP_KUBELET" ]]; then
  info "Previous backups found; restoring the runtime configuration before re-injecting the fault..."
  restore_from_backups
fi

info "Removing any previous workload from namespace $NS..."
kubectl -n "$NS" delete pod probe --ignore-not-found --force --grace-period=0 >/dev/null 2>&1 || true
delete_namespaces "$NS"

info "Backing up the containerd and kubelet configurations to $SCRIPT_DIR..."
read_remote "$NODE" /etc/containerd/config.toml "$BACKUP_CONTAINERD"
read_remote "$NODE" /var/lib/kubelet/config.yaml "$BACKUP_KUBELET"
if ssh -o BatchMode=yes "$NODE" "sudo test -f /var/lib/kubelet/instance-config.yaml"; then
  read_remote "$NODE" /var/lib/kubelet/instance-config.yaml "$BACKUP_INSTANCE_CONFIG"
fi
if ssh -o BatchMode=yes "$NODE" "sudo test -f /var/lib/kubelet/kubeadm-flags.env"; then
  read_remote "$NODE" /var/lib/kubelet/kubeadm-flags.env "$BACKUP_KUBEADM_FLAGS"
fi

info "Setting SystemdCgroup = false in the containerd configuration on $NODE..."
ssh -o BatchMode=yes "$NODE" \
  'sudo sed -i "s/^[[:space:]]*SystemdCgroup[[:space:]]*=[[:space:]]*true/SystemdCgroup = false/" /etc/containerd/config.toml' \
  || die "Could not edit the containerd configuration on $NODE."
if ! ssh -o BatchMode=yes "$NODE" \
  'sudo grep -Eq "^[[:space:]]*SystemdCgroup[[:space:]]*=[[:space:]]*false[[:space:]]*$" /etc/containerd/config.toml'; then
  die "Could not set 'SystemdCgroup = false' in /etc/containerd/config.toml on $NODE."
fi

info "Pointing the kubelet CRI endpoint at a non-existent socket on $NODE..."
ssh -o BatchMode=yes "$NODE" \
  'found=0
   for file in /var/lib/kubelet/config.yaml /var/lib/kubelet/instance-config.yaml /var/lib/kubelet/kubeadm-flags.env; do
     [ -f "$file" ] || continue
     sudo sed -i \
       -e "s#unix:///var/run/containerd/containerd.sock#unix:///var/run/containerd/containerd.sock.broken#g" \
       -e "s#unix:///run/containerd/containerd.sock#unix:///run/containerd/containerd.sock.broken#g" \
       "$file" || exit 1
     if sudo grep -Eq "containerRuntimeEndpoint:.*containerd\.sock\.broken|--container-runtime-endpoint=unix:///([^ ]*/)?containerd/containerd\.sock\.broken" "$file"; then
       found=1
     fi
   done
   [ "$found" -eq 1 ]' \
  || {
  die "Could not set and verify the containerd CRI endpoint in the kubelet configuration files on $NODE."
  }

info "Restarting containerd and kubelet on $NODE..."
restart_runtime "$NODE"

info "Waiting up to 120s for $NODE to report NotReady..."
wait_until 120 node_not_ready \
  || die "Node $NODE did not become NotReady within 120s."

info "Creating namespace $NS and Pod probe pinned to $NODE..."
kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: v1
kind: Pod
metadata:
  name: probe
  namespace: $NS
  labels:
    app: probe
spec:
  nodeSelector:
    kubernetes.io/hostname: $NODE
  containers:
    - name: probe
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Scenario ready. Affected worker: $NODE (recorded in node.txt)."
info "Namespace: $NS; Pod probe is pinned to that worker."
