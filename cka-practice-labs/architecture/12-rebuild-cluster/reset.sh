#!/usr/bin/env bash
# Restores a working 3-node cluster after the "Rebuild the cluster from scratch"
# exercise. Idempotent: a healthy cluster is only cleaned of the cka-a12
# namespace; an unhealthy one is rebuilt.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

CP_IP="${CP_IP:-192.168.56.10}"
K8S_VERSION="v1.36.7"
POD_SUBNET="10.244.0.0/16"
SERVICE_SUBNET="10.96.0.0/12"
KUBEADM_CONFIG="$SCRIPT_DIR/kubeadm-config.yaml"
WORKERS_FILE="$SCRIPT_DIR/workers.txt"
ADMIN_CONF=/etc/kubernetes/admin.conf
KCFG="$HOME/.kube/config"
NS=cka-a12

need_cmd kubectl "kubectl is required to inspect the cluster."
need_root_or_sudo

api_ready() {
  kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1
}

ready_count() {
  local out
  out="$(kubectl get nodes --no-headers 2>/dev/null || true)"
  awk '$2 == "Ready" {n++} END {print n + 0}' <<< "$out"
}

cluster_healthy() {
  api_ready && [[ "$(ready_count)" -eq 3 ]]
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

install_admin_kubeconfig() {
  [[ -f "$ADMIN_CONF" ]] || return 0
  info "Installing $ADMIN_CONF into $KCFG..."
  $SUDO install -d -m 0700 -o "$(id -u)" -g "$(id -g)" "$HOME/.kube"
  $SUDO cp "$ADMIN_CONF" "$KCFG"
  $SUDO chown "$(id -u):$(id -g)" "$KCFG"
  chmod 0600 "$KCFG"
  export KUBECONFIG="$KCFG"
}

# Prefer the control plane's admin.conf so that the health check does not depend
# on a kubeconfig the candidate may not have copied yet.
install_admin_kubeconfig

# Merge the saved worker names with the live ones. This keeps the full list
# when a partial rebuild has registered only one of the two workers.
FILE_WORKERS=()
if [[ -s "$WORKERS_FILE" ]]; then
  mapfile -t FILE_WORKERS < "$WORKERS_FILE"
fi

LIVE_WORKERS=()
if api_ready; then
  mapfile -t LIVE_WORKERS < <(worker_nodes)
fi

declare -A SEEN_WORKERS=()
WORKERS=()
for worker in "${FILE_WORKERS[@]}" "${LIVE_WORKERS[@]}"; do
  [[ -n "$worker" ]] || continue
  if [[ -z "${SEEN_WORKERS[$worker]:-}" ]]; then
    SEEN_WORKERS[$worker]=1
    WORKERS+=("$worker")
  fi
done

if [[ ${#WORKERS[@]} -gt 0 ]]; then
  printf '%s\n' "${WORKERS[@]}" > "$WORKERS_FILE"
fi

if cluster_healthy; then
  info "The cluster is healthy with 3 Ready nodes; nothing to rebuild."
  info "Deleting namespace $NS..."
  delete_namespaces "$NS"
  info "Reset complete."
  exit 0
fi

warn "The cluster is not healthy; rebuilding it."

if [[ ${#WORKERS[@]} -eq 0 ]]; then
  die "No worker names available (workers.txt is missing). Run setup.sh from an intact 3-node lab first."
fi
if [[ ${#WORKERS[@]} -ne 2 ]]; then
  die "Expected 2 worker names to rebuild the 3-node cluster, found ${#WORKERS[@]}."
fi

need_cmd kubeadm "kubeadm is required to rebuild the cluster."
need_cmd cilium "Install the Cilium CLI before running reset.sh."
need_cmd ssh "SSH access from the control-plane node is required for this exercise."

for worker in "${WORKERS[@]}"; do
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$worker" true >/dev/null 2>&1 \
    || die "Cannot SSH to worker $worker; cannot rebuild the cluster."
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$worker" "sudo -n true" >/dev/null 2>&1 \
    || die "Passwordless sudo is required on worker $worker."
done

CP_NAME="$(hostname -s)"
if api_ready; then
  discovered_cp="$(controlplane_node)"
  [[ -n "$discovered_cp" ]] && CP_NAME="$discovered_cp"
fi

need_init=0
if [[ -f "$ADMIN_CONF" ]]; then
  info "admin.conf exists; trying to recover the existing control plane..."
  $SUDO systemctl enable --now kubelet >/dev/null 2>&1 || true
  if wait_until 90 api_ready; then
    info "The control plane is responding."
  else
    warn "The control plane did not respond; it will be reset and re-initialized."
    need_init=1
  fi
else
  need_init=1
fi

if [[ "$need_init" -eq 1 ]]; then
  info "Cleaning the control-plane node..."
  $SUDO kubeadm reset -f >/dev/null 2>&1 || true
  $SUDO rm -rf /etc/cni/net.d
  $SUDO rm -rf /var/lib/etcd
  $SUDO systemctl stop kubelet || true

  info "Writing $KUBEADM_CONFIG and initializing the control plane..."
  $SUDO systemctl enable --now containerd >/dev/null 2>&1 || true
  write_kubeadm_config
  if ! $SUDO kubeadm init --config "$KUBEADM_CONFIG"; then
    die "kubeadm init failed; cannot rebuild the cluster."
  fi
  $SUDO systemctl enable --now kubelet >/dev/null 2>&1 || true
fi

install_admin_kubeconfig

if ! wait_until 180 api_ready; then
  die "The Kubernetes API did not become ready."
fi

if kubectl -n kube-system get daemonset cilium >/dev/null 2>&1; then
  info "Cilium is already installed; skipping the install step."
else
  info "Installing Cilium with ipam.mode=kubernetes..."
  if ! cilium install --set ipam.mode=kubernetes; then
    die "cilium install failed; cannot rebuild the cluster."
  fi
fi

# Nodes stay NotReady until the CNI runs. The Cilium DaemonSets must tolerate
# the bootstrap taints to break the deadlock.
for ds in cilium cilium-envoy; do
  if kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1; then
    kubectl -n kube-system patch daemonset "$ds" --type=merge \
      -p '{"spec":{"template":{"spec":{"tolerations":[{"operator":"Exists"}]}}}}' \
      >/dev/null 2>&1 || warn "Could not patch tolerations on DaemonSet $ds."
  fi
done

info "Waiting for the Cilium DaemonSet on the control plane..."
kubectl -n kube-system rollout status daemonset/cilium --timeout=300s >/dev/null 2>&1 \
  || warn "The Cilium DaemonSet is not fully ready yet."

if kubectl -n kube-system get deployment cilium-operator >/dev/null 2>&1; then
  kubectl -n kube-system rollout status deployment/cilium-operator --timeout=180s >/dev/null 2>&1 \
    || warn "The Cilium operator is not fully ready yet."
fi

join_cmd=""
if ! join_cmd="$($SUDO kubeadm token create --print-join-command --kubeconfig "$ADMIN_CONF" 2>/dev/null)"; then
  die "Could not create a kubeadm join command."
fi
[[ -n "$join_cmd" ]] || die "kubeadm returned an empty join command."
case "$join_cmd" in
  kubeadm\ join*) ;;
  *) die "Unexpected join command generated: $join_cmd" ;;
esac

for worker in "${WORKERS[@]}"; do
  if kubectl get node "$worker" >/dev/null 2>&1; then
    if ssh -o BatchMode=yes "$worker" \
      "sudo test -f /etc/kubernetes/kubelet.conf" >/dev/null 2>&1; then
      info "Worker $worker is already registered; ensuring kubelet is running."
      ssh -o BatchMode=yes "$worker" "sudo systemctl enable --now kubelet" >/dev/null 2>&1 \
        || warn "Could not start kubelet on $worker."
      continue
    fi
    warn "Worker $worker is registered but has no kubelet configuration; removing the stale Node object."
    kubectl delete node "$worker" >/dev/null 2>&1 || true
  fi

  info "Joining worker $worker..."
  ssh -o BatchMode=yes "$worker" \
    "sudo kubeadm reset -f >/dev/null 2>&1 || true; sudo rm -rf /etc/cni/net.d; sudo systemctl stop kubelet || true" \
    || die "Could not clean up worker $worker before joining."
  # kubeadm reset may leave containerd stopped or still starting; wait for the
  # CRI socket before the join preflight runs.
  ssh -o BatchMode=yes "$worker" \
    "sudo systemctl enable --now containerd >/dev/null 2>&1 || true; for i in \$(seq 1 60); do [ -S /run/containerd/containerd.sock ] || [ -S /var/run/containerd/containerd.sock ] && exit 0; sleep 1; done; exit 1" \
    || die "containerd did not become ready on worker $worker."
  joined=0
  for _attempt in 1 2 3; do
    # shellcheck disable=SC2029
    if ssh -o BatchMode=yes "$worker" "sudo $join_cmd"; then
      joined=1
      break
    fi
    sleep 5
  done
  [[ "$joined" -eq 1 ]] || die "kubeadm join failed on worker $worker."
done

info "Waiting up to 300s for 3 Ready nodes..."
if ! wait_until 300 cluster_healthy; then
  kubectl get nodes -o wide >&2 2>/dev/null || true
  die "The cluster did not reach 3 Ready nodes within 300s."
fi

info "Waiting for the cluster components..."
for ds in cilium cilium-envoy kube-proxy; do
  if kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1; then
    kubectl -n kube-system rollout status "daemonset/$ds" --timeout=180s >/dev/null 2>&1 \
      || warn "DaemonSet $ds is not fully ready yet."
  fi
done
kubectl -n kube-system rollout status deployment/coredns --timeout=180s >/dev/null 2>&1 \
  || warn "CoreDNS is not fully ready yet."

while IFS= read -r node; do
  [[ -n "$node" ]] || continue
  kubectl uncordon "$node" >/dev/null 2>&1 || true
done < <(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null || true)

info "Deleting namespace $NS..."
delete_namespaces "$NS"

info "Cluster rebuilt on $K8S_VERSION with 3 Ready nodes."
info "Reset complete."
