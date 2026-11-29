#!/usr/bin/env bash
# Shared helpers for the CKA practice labs.
# This file is meant to be sourced by setup.sh / validate.sh / reset.sh.
# Do not execute it directly.

CKA_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck disable=SC2034
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RED=$'\033[0;31m'
  C_GREEN=$'\033[0;32m'
  C_YELLOW=$'\033[0;33m'
  C_BLUE=$'\033[0;34m'
  C_BOLD=$'\033[1m'
  C_RESET=$'\033[0m'
else
  C_RED=""
  C_GREEN=""
  C_YELLOW=""
  C_BLUE=""
  C_BOLD=""
  C_RESET=""
fi

PASS_COUNT=0
FAIL_COUNT=0

info() { printf '%s[*]%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
warn() { printf '%s[!]%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf '%s✔ PASSED%s  %s\n' "$C_GREEN" "$C_RESET" "$*"
}
# fail <label> [expected] [actual]
fail() {
  local desc="$1" expected="${2:-}" actual="${3:-}"
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf '%s✘ FAILED%s  %s\n' "$C_RED" "$C_RESET" "$desc"
  [[ -n "$expected" ]] && printf '    expected: %s\n' "$expected"
  [[ -n "$actual" ]] && printf '    actual:   %s\n' "$actual"
  return 0
}
die() {
  printf '%s[ERROR]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
  exit 1
}

summary() {
  local total=$((PASS_COUNT + FAIL_COUNT))
  echo
  if [[ $FAIL_COUNT -eq 0 ]]; then
    printf '%s%d/%d checks passed%s\n' "$C_GREEN" "$PASS_COUNT" "$total" "$C_RESET"
    exit 0
  fi
  printf '%s%d/%d checks passed%s\n' "$C_RED" "$PASS_COUNT" "$total" "$C_RESET"
  exit 1
}

# check <label> <command> [args...]
# Runs a predicate; the label describes the requirement. A failure reports the
# exit code and the command output. Always returns 0 so the checklist continues.
check() {
  local desc="$1"
  shift
  local output rc detail
  if output="$("$@" 2>&1)"; then
    rc=0
  else
    rc=$?
  fi
  output="${output//$'\n'/ | }"
  output="${output:0:400}"
  if (( rc == 0 )); then
    pass "$desc"
  else
    detail="exit $rc"
    [[ -n "$output" ]] && detail+=" — $output"
    fail "$desc" "command succeeds (exit 0)" "$detail"
  fi
}

# check_eq <label> <actual> <expected>
check_eq() {
  local desc="$1" got="${2:-}" want="${3:-}"
  if [[ "$got" == "$want" ]]; then
    pass "$desc"
  else
    fail "$desc" "$want" "${got:-<empty>}"
  fi
}

# check_contains <label> <actual text> <expected substring>
check_contains() {
  local desc="$1" haystack="${2:-}" needle="${3:-}"
  if [[ "$haystack" == *"$needle"* ]]; then
    pass "$desc"
  else
    local shown="${haystack:0:400}"
    [[ ${#haystack} -gt 400 ]] && shown+="…"
    fail "$desc" "contains '$needle'" "${shown:-<empty>}"
  fi
}

ensure_workdir() {
  local dir="$1"
  if ! mkdir -p "$dir" 2>/dev/null; then
    die "Cannot create $dir."
  fi
  [[ -w "$dir" ]] || die "Directory $dir is not writable by $(id -un)."
}

need_kubectl() {
  command -v kubectl >/dev/null 2>&1 || die "kubectl not found in PATH."
  kubectl cluster-info >/dev/null 2>&1 || die "Cannot reach the Kubernetes API. Check your kubeconfig/context."
}

need_cmd() {
  local cmd="$1" hint="${2:-}"
  command -v "$cmd" >/dev/null 2>&1 || die "Required command '$cmd' not found. $hint"
}

# Sets SUDO to "" when already root, or "sudo" otherwise.
need_root_or_sudo() {
  if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
    SUDO=""
  else
    command -v sudo >/dev/null 2>&1 || die "This exercise needs root (or sudo) for node-level operations."
    SUDO="sudo"
  fi
}

wait_until() {
  local timeout="$1"
  shift
  local end=$((SECONDS + timeout))
  while ((SECONDS < end)); do
    if "$@" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  return 1
}

wait_pod_ready() {
  local ns="$1" pod="$2" timeout="${3:-120s}"
  kubectl -n "$ns" wait --for=condition=Ready "pod/$pod" --timeout="$timeout" >/dev/null 2>&1
}

worker_nodes() {
  kubectl get nodes -l '!node-role.kubernetes.io/control-plane' \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null
}

first_worker() {
  worker_nodes | head -n1
}

controlplane_node() {
  local name=""
  name=$(kubectl get nodes -l node-role.kubernetes.io/control-plane \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
  if [[ -z "$name" ]]; then
    name=$(kubectl get nodes -l node-role.kubernetes.io/master \
      -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
  fi
  printf '%s\n' "$name"
}

# Prints the cluster DNS domain (usually cluster.local) by reading a Pod's resolv.conf.
cluster_domain() {
  local ns="$1" pod="$2" domain=""
  domain=$(kubectl -n "$ns" exec "$pod" -- cat /etc/resolv.conf 2>/dev/null \
    | awk '/^search / {for (i = 2; i <= NF; i++) {if ($i ~ /\.svc\./) {sub(/^[^.]*\.svc\./, "", $i); print $i; exit}}}')
  [[ -n "$domain" ]] || domain="cluster.local"
  printf '%s\n' "$domain"
}

# Downloads etcd/etcdctl/etcdutl into the repository's tools directory when needed.
# Sets ETCD, ETCDCTL and ETCDUTL.
ensure_etcd_tools() {
  ETCD="$(command -v etcd 2>/dev/null || true)"
  ETCDCTL="$(command -v etcdctl 2>/dev/null || true)"
  ETCDUTL="$(command -v etcdutl 2>/dev/null || true)"
  if [[ -n "$ETCD" && -n "$ETCDCTL" && -n "$ETCDUTL" ]]; then
    return 0
  fi

  local version="v3.5.17"
  local arch tool_dir tmp
  arch="$(uname -m)"
  case "$arch" in
    x86_64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) die "Unsupported CPU architecture '$arch' for the etcd tools download." ;;
  esac

  tool_dir="$CKA_REPO_ROOT/tools/etcd-$version"
  if [[ ! -x "$tool_dir/etcd" || ! -x "$tool_dir/etcdctl" || ! -x "$tool_dir/etcdutl" ]]; then
    mkdir -p "$tool_dir" || die "Cannot create $tool_dir"
    tmp="$(mktemp -d)"
    info "Downloading etcd tools ($version, linux-$arch)..."
    if ! curl -fsSL \
      "https://github.com/etcd-io/etcd/releases/download/$version/etcd-$version-linux-$arch.tar.gz" \
      -o "$tmp/etcd.tgz"; then
      rm -rf "$tmp"
      die "Could not download etcd tools. Install 'etcd-client' (etcd, etcdctl and etcdutl) with your package manager and re-run."
    fi
    tar -xzf "$tmp/etcd.tgz" -C "$tmp" || die "Could not extract the etcd tools archive."
    cp "$tmp/etcd-$version-linux-$arch/etcd" "$tool_dir/" || die "etcd missing from archive."
    cp "$tmp/etcd-$version-linux-$arch/etcdctl" "$tool_dir/" || die "etcdctl missing from archive."
    cp "$tmp/etcd-$version-linux-$arch/etcdutl" "$tool_dir/" || die "etcdutl missing from archive."
    rm -rf "$tmp"
  fi
  ETCD="$tool_dir/etcd"
  ETCDCTL="$tool_dir/etcdctl"
  ETCDUTL="$tool_dir/etcdutl"
}

# Ensures the Rancher local-path provisioner and the 'local-path' StorageClass exist.
ensure_local_path() {
  local provisioner=""
  provisioner=$(kubectl get storageclass local-path -o jsonpath='{.provisioner}' 2>/dev/null || true)
  if [[ "$provisioner" == "rancher.io/local-path" ]]; then
    return 0
  fi

  info "No usable 'local-path' StorageClass found; installing Rancher local-path-provisioner..."
  kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.30/deploy/local-path-storage.yaml >/dev/null \
    || die "Could not install local-path-provisioner (internet access required). Install it manually and re-run."
  kubectl -n local-path-storage rollout status deployment/local-path-provisioner --timeout=180s >/dev/null \
    || die "local-path-provisioner did not become ready."

  provisioner=$(kubectl get storageclass local-path -o jsonpath='{.provisioner}' 2>/dev/null || true)
  [[ "$provisioner" == "rancher.io/local-path" ]] \
    || die "StorageClass 'local-path' exists but does not use rancher.io/local-path."
}

# Ensures the Gateway API CRDs are installed. A Gateway controller is NOT installed.
ensure_gateway_api() {
  if kubectl get crd httproutes.gateway.networking.k8s.io >/dev/null 2>&1; then
    return 0
  fi
  info "Gateway API CRDs not found; installing the standard channel (v1.2.1)..."
  kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.1/standard-install.yaml >/dev/null \
    || die "Could not install the Gateway API CRDs (internet access required)."
  kubectl wait --for=condition=Established \
    crd/httproutes.gateway.networking.k8s.io --timeout=60s >/dev/null \
    || die "Gateway API CRDs were applied but did not become Established."
}

# Ensures ingress-nginx is installed and Available. The Service is type NodePort
# (bare-metal manifest); query its http nodePort with:
#   kubectl -n ingress-nginx get svc ingress-nginx-controller \
#     -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}'
ensure_ingress_nginx() {
  if kubectl -n ingress-nginx get deployment ingress-nginx-controller >/dev/null 2>&1; then
    kubectl -n ingress-nginx wait --for=condition=Available \
      deployment/ingress-nginx-controller --timeout=300s >/dev/null 2>&1 || true
    return 0
  fi
  info "Installing ingress-nginx (controller-v1.13.3)..."
  kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.13.3/deploy/static/provider/baremetal/deploy.yaml >/dev/null \
    || die "Could not install ingress-nginx (internet access required)."
  kubectl -n ingress-nginx wait --for=condition=Available \
    deployment/ingress-nginx-controller --timeout=300s >/dev/null \
    || die "ingress-nginx controller did not become Available."
}

# Ensures metrics-server is installed and serving metrics.k8s.io. The kubelet
# serving certificates of a kubeadm lab are self-signed, hence the
# --kubelet-insecure-tls flag.
ensure_metrics_server() {
  if kubectl get apiservice v1beta1.metrics.k8s.io >/dev/null 2>&1 \
     && kubectl top nodes >/dev/null 2>&1; then
    return 0
  fi
  info "Installing metrics-server (v0.7.2)..."
  kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.7.2/components.yaml >/dev/null \
    || die "Could not install metrics-server (internet access required)."
  kubectl -n kube-system patch deployment metrics-server --type=json \
    -p='[{"op": "add", "path": "/spec/template/spec/containers/0/args/-", "value": "--kubelet-insecure-tls"}]' >/dev/null 2>&1 || true
  kubectl -n kube-system rollout status deployment/metrics-server --timeout=180s >/dev/null \
    || die "metrics-server did not become ready."
  wait_until 60 kubectl top nodes || true
}

# Ensures MetalLB is installed (controller + speakers). Pools/ advertisements are
# left to the exercise.
ensure_metallb() {
  if kubectl -n metallb-system get deployment controller >/dev/null 2>&1; then
    kubectl -n metallb-system wait --for=condition=Available \
      deployment/controller --timeout=300s >/dev/null 2>&1 || true
    return 0
  fi
  info "Installing MetalLB (v0.14.9)..."
  kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/v0.14.9/config/manifests/metallb-native.yaml >/dev/null \
    || die "Could not install MetalLB (internet access required)."
  kubectl -n metallb-system wait --for=condition=Available \
    deployment/controller --timeout=300s >/dev/null \
    || die "MetalLB controller did not become Available."
}

# ---------------------------------------------------------------------------
# Helpers shared by the targeted series (troubleshooting / architecture /
# networking / mini-exams).
# ---------------------------------------------------------------------------

# Deletes namespaces idempotently and waits for termination.
delete_namespaces() {
  local ns
  for ns in "$@"; do
    kubectl delete namespace "$ns" --ignore-not-found --wait=true --timeout=180s >/dev/null 2>&1 || true
  done
}

# Accepts "180" or "180s" and prints a kubectl-compatible duration.
duration() {
  local value="$1"
  [[ "$value" =~ ^[0-9]+$ ]] && value="${value}s"
  printf '%s\n' "$value"
}

# Waits for a Deployment rollout and for every replica to be Ready.
wait_deployment() {
  local ns="$1" name="$2" timeout want ready
  timeout=$(duration "${3:-180s}")
  kubectl -n "$ns" rollout status "deployment/$name" --timeout="$timeout" >/dev/null 2>&1 || return 1
  want=$(kubectl -n "$ns" get deployment "$name" -o jsonpath='{.spec.replicas}' 2>/dev/null || echo 0)
  ready=$(kubectl -n "$ns" get deployment "$name" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)
  (( ${ready:-0} >= ${want:-1} ))
}

pod_phase() {
  kubectl -n "$1" get pod "$2" -o jsonpath='{.status.phase}' 2>/dev/null || true
}

pod_ready() {
  [[ "$(kubectl -n "$1" get pod "$2" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
}

pod_ip() {
  kubectl -n "$1" get pod "$2" -o jsonpath='{.status.podIP}' 2>/dev/null || true
}

# Ready endpoint addresses published through EndpointSlices for a Service.
endpoint_addresses() {
  kubectl -n "$1" get endpointslices -l "kubernetes.io/service-name=$2" \
    -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]}{"\n"}{end}' 2>/dev/null \
    | sed '/^$/d' | sort -u
}

endpoint_count() {
  endpoint_addresses "$1" "$2" | wc -l | tr -d ' '
}

node_internal_ip() {
  kubectl get node "$1" \
    -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null || true
}

ready_worker_count() {
  kubectl get nodes -l '!node-role.kubernetes.io/control-plane' --no-headers 2>/dev/null \
    | awk '$2 == "Ready" {n++} END {print n + 0}'
}

# Fails unless the current host is a kubeadm control-plane node.
require_kubeadm_control_plane() {
  [[ -d /etc/kubernetes/manifests ]] \
    || die "This exercise must run on a kubeadm control-plane node (/etc/kubernetes/manifests is missing)."
  [[ -f /etc/kubernetes/pki/ca.crt ]] \
    || die "kubeadm PKI not found under /etc/kubernetes/pki."
}

ensure_helm() {
  need_cmd helm "Install Helm 3: https://helm.sh/docs/intro/install/"
}

# --- CoreDNS helpers -------------------------------------------------------
coredns_get_corefile() {
  kubectl -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' 2>/dev/null || true
}

# Replaces data.Corefile with the content of $1 and restarts CoreDNS.
coredns_set_corefile() {
  local file="$1" patch
  [[ -f "$file" ]] || die "Corefile not found: $file"
  patch=$(mktemp)
  {
    echo "data:"
    echo "  Corefile: |"
    sed 's/^/    /' "$file"
  } > "$patch"
  kubectl -n kube-system patch configmap coredns --type=merge --patch-file "$patch" >/dev/null \
    || { rm -f "$patch"; die "Could not patch the CoreDNS ConfigMap."; }
  rm -f "$patch"
  coredns_restart
}

coredns_restart() {
  kubectl -n kube-system rollout restart deployment/coredns >/dev/null 2>&1 || true
  kubectl -n kube-system rollout status deployment/coredns --timeout=120s >/dev/null 2>&1 || true
}

# Picks a Ready worker, writes its name to $1 (default ./node.txt) and prints it.
record_worker() {
  local out="${1:-node.txt}" node
  node=$(first_worker)
  [[ -n "$node" ]] || die "No worker node found; this exercise needs a 3-node lab."
  printf '%s\n' "$node" > "$out"
  printf '%s\n' "$node"
}
