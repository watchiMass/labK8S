#!/usr/bin/env bash
# Validates the "Worker runtime recovery" exercise.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

NS=cka-a10
NODE_FILE="$SCRIPT_DIR/node.txt"

if ! command -v kubectl >/dev/null 2>&1; then
  fail "kubectl available in PATH" "command found" "not found"
  summary
fi

if ! kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1; then
  fail "Kubernetes API reachable with the current kubeconfig" "GET /readyz succeeds" "unreachable"
  summary
fi

NODE=""
if [[ -f "$NODE_FILE" ]]; then
  NODE="$(head -n1 "$NODE_FILE")"
fi
if [[ -z "$NODE" ]]; then
  fail "node.txt exists" "resource exists / setup.sh has been run" "not found"
  summary
fi

info "Validating the runtime and node state on $NODE..."

ready=$(kubectl get node "$NODE" \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check_eq "Node $NODE reports Ready=True" "$ready" "True"

kubelet_state=$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
  "systemctl is-active kubelet" 2>/dev/null || true)
check_eq "kubelet is active on $NODE" "$kubelet_state" "active"

containerd_state=$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
  "systemctl is-active containerd" 2>/dev/null || true)
check_eq "containerd is active on $NODE" "$containerd_state" "active"

if ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
  'sudo grep -Eq "^[[:space:]]*SystemdCgroup[[:space:]]*=[[:space:]]*true[[:space:]]*$" /etc/containerd/config.toml' \
  2>/dev/null; then
  pass "containerd uses SystemdCgroup = true on $NODE"
else
  fail "containerd on $NODE uses SystemdCgroup = true" "SystemdCgroup = true in /etc/containerd/config.toml" "not set or file unreadable"
fi

cri_configs=(
  /var/lib/kubelet/config.yaml
  /var/lib/kubelet/instance-config.yaml
  /var/lib/kubelet/kubeadm-flags.env
)
cri_endpoint_values=$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
  "sudo grep -hE 'containerRuntimeEndpoint:|--container-runtime-endpoint=' ${cri_configs[*]}" 2>/dev/null \
  | grep -Eo 'unix:///[^ \" ]*containerd/containerd\.sock(\.broken)?' \
  || true)
cri_endpoint="${cri_endpoint_values%%$'\n'*}"
if [[ -n "$cri_endpoint_values" && "$cri_endpoint_values" == *containerd.sock* && "$cri_endpoint_values" != *broken* ]]; then
  pass "kubelet points at the containerd CRI socket on $NODE ($cri_endpoint)"
else
  fail "kubelet CRI endpoint on $NODE points at the containerd socket" "containerd socket without '.broken'" "${cri_endpoint_values:-empty}"
fi

wait_pod_ready "$NS" probe 120 || true
phase=$(pod_phase "$NS" probe)
check_eq "Pod probe is Running" "$phase" "Running"

pod_node=$(kubectl -n "$NS" get pod probe -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
check_eq "Pod probe runs on $NODE" "$pod_node" "$NODE"

summary
