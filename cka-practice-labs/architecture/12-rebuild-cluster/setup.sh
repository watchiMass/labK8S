#!/usr/bin/env bash
# Prepares the "Rebuild the cluster from scratch" scenario.
# WARNING: this script destroys the Kubernetes cluster on all nodes.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

CP_IP="${CP_IP:-192.168.56.10}"
K8S_VERSION="v1.36.7"
POD_SUBNET="10.244.0.0/16"
SERVICE_SUBNET="10.96.0.0/12"
KUBEADM_CONFIG="$SCRIPT_DIR/kubeadm-config.yaml"
WORKERS_FILE="$SCRIPT_DIR/workers.txt"

need_root_or_sudo
need_cmd kubeadm "This exercise must run on a kubeadm control-plane node."
need_cmd kubectl "kubectl is required to discover the cluster before resetting it."
need_cmd ssh "SSH access from the control-plane node is required for this exercise."
need_cmd cilium "Install the Cilium CLI before running this exercise (see README.md)."

# Use the local admin.conf for discovery when it exists, so that an unrelated
# kubeconfig cannot make us reset the wrong cluster. The temporary copy is
# removed on exit and never overwrites the candidate's ~/.kube/config.
if [[ -f /etc/kubernetes/admin.conf ]]; then
  TMP_KUBECONFIG="$(mktemp)"
  trap 'rm -f "$TMP_KUBECONFIG"' EXIT
  chmod 0600 "$TMP_KUBECONFIG"
  $SUDO cat /etc/kubernetes/admin.conf > "$TMP_KUBECONFIG"
  export KUBECONFIG="$TMP_KUBECONFIG"
fi

if [[ -f /etc/kubernetes/pki/ca.crt ]]; then
  require_kubeadm_control_plane
fi

api_ready() {
  kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1
}

write_kubeadm_config() {
  cat > "$KUBEADM_CONFIG" <<YAML
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
kubernetesVersion: ${K8S_VERSION}
controlPlaneEndpoint: ${CP_IP}:6443
networking:
  podSubnet: ${POD_SUBNET}
  serviceSubnet: ${SERVICE_SUBNET}
apiServer:
  certSANs:
    - ${CP_IP}
    - ${CP_NAME}
    - 127.0.0.1
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: ${CP_IP}
  bindPort: 6443
nodeRegistration:
  criSocket: unix:///var/run/containerd/containerd.sock
YAML
}

CP_NAME=""
FILE_WORKERS=()
if [[ -s "$WORKERS_FILE" ]]; then
  mapfile -t FILE_WORKERS < "$WORKERS_FILE"
fi

LIVE_WORKERS=()
if api_ready; then
  CP_NAME="$(controlplane_node)"
  [[ -n "$CP_NAME" ]] || CP_NAME="$(hostname -s)"
  mapfile -t LIVE_WORKERS < <(worker_nodes)
else
  warn "The Kubernetes API is not reachable; assuming the cluster was already reset."
  CP_NAME="$(hostname -s)"
fi

# Merge saved and live worker names so that a previous partial rebuild does not
# hide one of the two workers.
declare -A SEEN_WORKERS=()
WORKERS=()
for worker in "${FILE_WORKERS[@]}" "${LIVE_WORKERS[@]}"; do
  [[ -n "$worker" ]] || continue
  if [[ -z "${SEEN_WORKERS[$worker]:-}" ]]; then
    SEEN_WORKERS[$worker]=1
    WORKERS+=("$worker")
  fi
done

if [[ ${#WORKERS[@]} -ne 2 ]]; then
  die "Expected exactly two worker nodes, found ${#WORKERS[@]}. Run this exercise on the 3-node Vagrant lab."
fi
[[ -n "$CP_NAME" ]] || CP_NAME="$(hostname -s)"

info "Control-plane node: $CP_NAME"
info "Worker nodes: ${WORKERS[*]}"

for worker in "${WORKERS[@]}"; do
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$worker" true >/dev/null 2>&1 \
    || die "Cannot SSH to worker $worker. Run from the control-plane node with passwordless SSH."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$worker" "sudo -n true" >/dev/null 2>&1 \
    || die "Passwordless sudo is required on worker $worker."
done

printf '%s\n' "${WORKERS[@]}" > "$WORKERS_FILE"

info "Writing $KUBEADM_CONFIG..."
write_kubeadm_config

for worker in "${WORKERS[@]}"; do
  info "Resetting worker $worker..."
  ssh -o BatchMode=yes "$worker" "sudo systemctl enable --now containerd" >/dev/null 2>&1 || true
  ssh -o BatchMode=yes "$worker" "sudo kubeadm reset -f" >/dev/null 2>&1 \
    || warn "kubeadm reset returned a non-zero status on worker $worker; continuing."
  ssh -o BatchMode=yes "$worker" "sudo rm -rf /etc/cni/net.d; sudo systemctl stop kubelet" \
    || die "Could not clean up the CNI configuration or stop kubelet on worker $worker."
  ssh -o BatchMode=yes "$worker" "sudo systemctl enable --now containerd" >/dev/null 2>&1 || true
done

info "Resetting the control plane..."
$SUDO systemctl enable --now containerd >/dev/null 2>&1 || true
$SUDO kubeadm reset -f >/dev/null 2>&1 \
  || warn "kubeadm reset returned a non-zero status on the control plane; continuing."
$SUDO rm -rf /etc/cni/net.d
$SUDO rm -rf /var/lib/etcd
$SUDO systemctl stop kubelet || true

api_down() {
  ! kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1
}

if wait_until 60 api_down; then
  info "The Kubernetes API is down, as expected."
else
  warn "The Kubernetes API still answers; the reset may be incomplete."
fi

warn "The Kubernetes API is DOWN. The cluster must be rebuilt from scratch."
info "kubeadm configuration: $KUBEADM_CONFIG"
info "Worker names: $WORKERS_FILE"
info "Scenario ready. Follow README.md to rebuild the cluster."
