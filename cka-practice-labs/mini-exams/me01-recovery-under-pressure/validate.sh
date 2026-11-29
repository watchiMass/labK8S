#!/usr/bin/env bash
# Validates the five incidents of the "Recovery under pressure" mini-exam.
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS_NODE=cka-me01-node
NS_SCHED=cka-me01-sched
NS_SVC=cka-me01-svc
NS_RBAC=cka-me01-rbac
NS_STORAGE=cka-me01-storage
PV=data-pv

SCORE=0

# Award points for a criterion that compares two values.
award_eq() {
  local pts="$1" desc="$2" got="${3:-}" want="${4:-}"
  if [[ "$got" == "$want" ]]; then
    pass "$desc"
    SCORE=$((SCORE + pts))
  else
    fail "$desc" "$want" "${got:-<empty>}"
  fi
}

# Award points for a criterion that looks for a substring.
award_contains() {
  local pts="$1" desc="$2" haystack="${3:-}" needle="$4"
  if [[ "$haystack" == *"$needle"* ]]; then
    pass "$desc"
    SCORE=$((SCORE + pts))
  else
    fail "$desc" "contains '$needle'" "${haystack:-<empty>}"
  fi
}

NODE=""
if [[ -f "$SCRIPT_DIR/node.txt" ]]; then
  NODE=$(cat "$SCRIPT_DIR/node.txt" 2>/dev/null || true)
fi

# ---------------------------------------------------------------------------
# Task 1 - node health (25 points)
# ---------------------------------------------------------------------------
info "Task 1/5 - node health (25 points)"
if [[ -z "$NODE" ]]; then
  fail "kubelet is active on the worker" "resource exists / setup.sh has been run" "node.txt not found"
  fail "kubelet is enabled at boot on the worker" "resource exists / setup.sh has been run" "node.txt not found"
  fail "the worker reports Ready=True" "resource exists / setup.sh has been run" "node.txt not found"
  fail "Pod probe is Running on the worker" "resource exists / setup.sh has been run" "node.txt not found"
else
  active=$(timeout 20 ssh -o BatchMode=yes -o ConnectTimeout=5 "$NODE" \
    "systemctl is-active kubelet" 2>/dev/null || true)
  award_eq 5 "kubelet is active on $NODE" "$active" "active"

  enabled=$(timeout 20 ssh -o BatchMode=yes -o ConnectTimeout=5 "$NODE" \
    "systemctl is-enabled kubelet" 2>/dev/null || true)
  award_eq 5 "kubelet is enabled at boot on $NODE" "$enabled" "enabled"

  node_ready() {
    [[ "$(kubectl get node "$NODE" \
      -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" == "True" ]]
  }
  if [[ "$active" == "active" ]]; then
    wait_until 120 node_ready || true
  fi
  ready=$(kubectl get node "$NODE" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  award_eq 10 "Node $NODE reports Ready=True" "$ready" "True"

  probe_ok() {
    [[ "$(pod_phase "$NS_NODE" probe)" == "Running" \
      && "$(kubectl -n "$NS_NODE" get pod probe \
        -o jsonpath='{.spec.nodeName}' 2>/dev/null)" == "$NODE" ]]
  }
  if [[ "$ready" == "True" ]]; then
    wait_until 90 probe_ok || true
  fi
  probe_state=$(pod_phase "$NS_NODE" probe)
  probe_node=$(kubectl -n "$NS_NODE" get pod probe \
    -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
  if [[ "$probe_state" == "Running" && "$probe_node" == "$NODE" ]]; then
    pass "Pod probe is Running on $NODE"
    SCORE=$((SCORE + 5))
  else
    fail "Pod probe is Running on $NODE" "phase Running on node $NODE" "phase '${probe_state:-none}' on node '${probe_node:-none}'"
  fi
fi

# ---------------------------------------------------------------------------
# Task 2 - scheduling (20 points)
# ---------------------------------------------------------------------------
info "Task 2/5 - scheduling (20 points)"
scheduler_ready() {
  local ready
  ready=$(kubectl -n kube-system get pods -l component=kube-scheduler \
    -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
    | grep -c '^True$' || true)
  [[ "${ready:-0}" -ge 1 ]]
}
if ! scheduler_ready; then
  wait_until 120 scheduler_ready || true
fi
if scheduler_ready; then
  pass "The kube-scheduler static Pod is Ready"
  SCORE=$((SCORE + 12))
else
  fail "The kube-scheduler static Pod is Ready" "at least 1 Ready kube-scheduler Pod" "none found"
fi

if kubectl -n "$NS_SCHED" get deployment pending >/dev/null 2>&1; then
  wait_deployment "$NS_SCHED" pending 90 || true
fi
sched_spec=$(kubectl -n "$NS_SCHED" get deployment pending \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
sched_ready=$(kubectl -n "$NS_SCHED" get deployment pending \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
award_eq 8 "Deployment pending is 1/1 Ready" \
  "${sched_spec:-0}/${sched_ready:-0}" "1/1"

# ---------------------------------------------------------------------------
# Task 3 - service reachability (20 points)
# ---------------------------------------------------------------------------
info "Task 3/5 - service reachability (20 points)"
ready_endpoints=$(kubectl -n "$NS_SVC" get endpointslices \
  -l "kubernetes.io/service-name=web" \
  -o jsonpath='{range .items[*].endpoints[?(@.conditions.ready==true)]}{.addresses[0]}{"\n"}{end}' 2>/dev/null \
  | sed '/^$/d' | wc -l | tr -d ' ' || true)
award_eq 7 "Service web publishes 2 ready endpoints" "$ready_endpoints" "2"

http_code=$(timeout 20 kubectl -n "$NS_SVC" exec client -- \
  curl -fsS --max-time 5 -o /dev/null -w '%{http_code}' \
  "http://web.$NS_SVC.svc.cluster.local/" 2>/dev/null || true)
award_eq 7 "Pod client receives HTTP 200 from Service web" "$http_code" "200"

web_image=$(kubectl -n "$NS_SVC" get deployment web \
  -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
award_eq 3 "Deployment web still runs nginx:1.27-alpine" "$web_image" "nginx:1.27-alpine"

web_replicas=$(kubectl -n "$NS_SVC" get deployment web \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || true)
award_eq 3 "Deployment web still has 2 replicas" "$web_replicas" "2"

# ---------------------------------------------------------------------------
# Task 4 - RBAC (15 points)
# ---------------------------------------------------------------------------
info "Task 4/5 - RBAC (15 points)"
reporter_logs=$(kubectl -n "$NS_RBAC" logs deployment/reporter --tail=200 2>/dev/null || true)
if [[ "$reporter_logs" != *REPORT_OK* ]]; then
  for _ in $(seq 1 15); do
    sleep 2
    reporter_logs=$(kubectl -n "$NS_RBAC" logs deployment/reporter --tail=200 2>/dev/null || true)
    [[ "$reporter_logs" == *REPORT_OK* ]] && break
  done
fi
award_contains 7 "Deployment reporter logs REPORT_OK" "$reporter_logs" "REPORT_OK"

SA="system:serviceaccount:$NS_RBAC:report-runner"
can_list_pods=$(timeout 20 kubectl auth can-i list pods --as="$SA" -n "$NS_RBAC" 2>/dev/null || true)
award_eq 4 "ServiceAccount report-runner can list Pods in $NS_RBAC" "$can_list_pods" "yes"

sa_exists=$(kubectl -n "$NS_RBAC" get serviceaccount report-runner -o name 2>/dev/null || true)
if [[ -n "$sa_exists" ]]; then
  can_get_secrets=$(timeout 20 kubectl auth can-i get secrets --as="$SA" -n "$NS_RBAC" 2>/dev/null || true)
  award_eq 4 "ServiceAccount report-runner cannot get Secrets in $NS_RBAC" "$can_get_secrets" "no"
else
  fail "ServiceAccount report-runner cannot get Secrets in $NS_RBAC" "ServiceAccount report-runner exists and cannot get Secrets" "ServiceAccount not found"
fi

# ---------------------------------------------------------------------------
# Task 5 - storage (20 points)
# ---------------------------------------------------------------------------
info "Task 5/5 - storage (20 points)"
pvc_phase=$(kubectl -n "$NS_STORAGE" get pvc data \
  -o jsonpath='{.status.phase}' 2>/dev/null || true)
award_eq 6 "PVC data is Bound" "$pvc_phase" "Bound"

if kubectl -n "$NS_STORAGE" get deployment writer >/dev/null 2>&1; then
  wait_deployment "$NS_STORAGE" writer 120 || true
fi
writer_ready=$(kubectl -n "$NS_STORAGE" get deployment writer \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
award_eq 6 "Deployment writer has 1 ready replica" "${writer_ready:-0}" "1"

writer_pod=$(kubectl -n "$NS_STORAGE" get pods -l app=writer \
  -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
writer_content=""
if [[ -n "$writer_pod" ]]; then
  writer_content=$(timeout 20 kubectl -n "$NS_STORAGE" exec "$writer_pod" -- \
    cat /data/ready 2>/dev/null | tr -d '\r\n' || true)
fi
award_eq 4 "File /data/ready contains 'ready'" "$writer_content" "ready"

pv_capacity=$(kubectl get pv "$PV" \
  -o jsonpath='{.spec.capacity.storage}' 2>/dev/null || true)
award_eq 4 "PV data-pv keeps its 1Gi capacity" "$pv_capacity" "1Gi"

# ---------------------------------------------------------------------------
# Final score
# ---------------------------------------------------------------------------
echo
printf 'Score: %d/100\n' "$SCORE"
if [[ "$SCORE" -ne 100 && "$FAIL_COUNT" -eq 0 ]]; then
  fail "Final score is 100/100" "100/100" "$SCORE/100"
fi
summary
