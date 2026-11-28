#!/usr/bin/env bash
# Prepares the five incidents of the "Recovery under pressure" mini-exam.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
require_kubeadm_control_plane
need_root_or_sudo
need_cmd ssh
need_cmd timeout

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

# ---------------------------------------------------------------------------
# Restore leftover global faults from a previous, possibly partial, run.
# ---------------------------------------------------------------------------
OLD_NODE=""
if [[ -f "$NODE_FILE" ]]; then
  OLD_NODE=$(cat "$NODE_FILE" 2>/dev/null || true)
fi

if [[ -f "$SCHED_BACKUP" ]]; then
  info "Restoring the kube-scheduler manifest from the previous run..."
  $SUDO cp "$SCHED_BACKUP" "$SCHED_MANIFEST" \
    || warn "Could not restore $SCHED_MANIFEST from $SCHED_BACKUP."
  rm -f "$SCHED_BACKUP"
fi

if [[ -n "$OLD_NODE" ]]; then
  info "Re-enabling kubelet on previously affected node $OLD_NODE..."
  timeout 30 ssh -o BatchMode=yes -o ConnectTimeout=5 "$OLD_NODE" \
    "sudo systemctl enable --now kubelet" >/dev/null 2>&1 || true
fi

info "Uncordoning all nodes..."
for node in $(kubectl get nodes \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null); do
  kubectl uncordon "$node" >/dev/null 2>&1 || true
done

# ---------------------------------------------------------------------------
# Clean the namespaces, the PV and the runtime files of the previous run.
# ---------------------------------------------------------------------------
info "Resetting namespaces $NS_NODE, $NS_SCHED, $NS_SVC, $NS_RBAC and $NS_STORAGE..."
delete_namespaces "$NS_NODE" "$NS_SCHED" "$NS_SVC" "$NS_RBAC" "$NS_STORAGE"

info "Deleting PersistentVolume $PV..."
kubectl delete pv "$PV" --ignore-not-found --wait=true --timeout=120s >/dev/null 2>&1 || true
rm -f "$NODE_FILE"

if [[ -n "$OLD_NODE" ]]; then
  if [[ "$OLD_NODE" == "$(hostname)" || "$OLD_NODE" == "$(hostname -s 2>/dev/null || true)" ]]; then
    $SUDO rm -rf "$DATA_DIR" || true
  else
    timeout 30 ssh -o BatchMode=yes -o ConnectTimeout=5 "$OLD_NODE" \
      "sudo rm -rf '$DATA_DIR'" >/dev/null 2>&1 || true
  fi
fi

# ---------------------------------------------------------------------------
# Pick the worker used by Task 1 (kubelet) and Task 5 (local PV).
# ---------------------------------------------------------------------------
NODE=$(record_worker "$NODE_FILE") \
  || die "No worker node found; this mini-exam needs the 3-node kubeadm lab."
info "Selected worker: $NODE (recorded in $NODE_FILE)"

timeout 30 ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" true \
  || die "Cannot SSH to $NODE. Run this mini-exam from the control-plane node with worker SSH access."

for ns in "$NS_NODE" "$NS_SCHED" "$NS_SVC" "$NS_RBAC" "$NS_STORAGE"; do
  kubectl create namespace "$ns" >/dev/null
done

# ---------------------------------------------------------------------------
# Task 3 - Service reachability: healthy workloads, broken Service.
# ---------------------------------------------------------------------------
info "Task 3: creating Deployment web, Pod client and Service web..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: cka-me01-svc
  labels:
    app: web
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      affinity:
        podAntiAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
            - weight: 100
              podAffinityTerm:
                labelSelector:
                  matchLabels:
                    app: web
                topologyKey: kubernetes.io/hostname
      containers:
        - name: web
          image: nginx:1.27-alpine
          ports:
            - name: http
              containerPort: 80
          readinessProbe:
            httpGet:
              path: /
              port: http
            periodSeconds: 2
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: cka-me01-svc
  labels:
    app: client
spec:
  containers:
    - name: client
      image: curlimages/curl:8.10.1
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: cka-me01-svc
spec:
  type: ClusterIP
  selector:
    app: web-frontend
  ports:
    - name: http
      port: 80
      targetPort: 8080
YAML

wait_deployment "$NS_SVC" web 240 \
  || die "Deployment web did not become ready. Check image pulls with: kubectl -n $NS_SVC get pods"
kubectl -n "$NS_SVC" wait --for=condition=Ready pod/client --timeout=180s >/dev/null \
  || die "Pod client did not become ready."

# ---------------------------------------------------------------------------
# Task 4 - RBAC: healthy Role, broken RoleBinding subject.
# ---------------------------------------------------------------------------
info "Task 4: creating ServiceAccount report-runner and Deployment reporter..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: v1
kind: ServiceAccount
metadata:
  name: report-runner
  namespace: cka-me01-rbac
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: cka-me01-rbac
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: report-runner-binding
  namespace: cka-me01-rbac
subjects:
  - kind: ServiceAccount
    name: report-run
    namespace: cka-me01-rbac
roleRef:
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: reporter
  namespace: cka-me01-rbac
  labels:
    app: reporter
spec:
  replicas: 1
  selector:
    matchLabels:
      app: reporter
  template:
    metadata:
      labels:
        app: reporter
    spec:
      serviceAccountName: report-runner
      containers:
        - name: reporter
          image: alpine/k8s:1.36.2
          command:
            - sh
            - -c
            - |
              while true; do
                if kubectl get pods -n cka-me01-rbac -o name; then
                  echo REPORT_OK
                else
                  echo REPORT_FORBIDDEN
                fi
                sleep 5
              done
YAML

wait_deployment "$NS_RBAC" reporter 240 \
  || die "Deployment reporter did not become ready. Check image pulls with: kubectl -n $NS_RBAC get pods"

info "Waiting for the reporter logs to show REPORT_FORBIDDEN..."
deadline=$((SECONDS + 120))
seen_forbidden=0
while (( SECONDS < deadline )); do
  logs=$(kubectl -n "$NS_RBAC" logs deployment/reporter --tail=50 2>/dev/null || true)
  if [[ "$logs" == *REPORT_FORBIDDEN* ]]; then
    seen_forbidden=1
    break
  fi
  sleep 3
done
if [[ "$seen_forbidden" -ne 1 ]]; then
  die "The reporter did not log REPORT_FORBIDDEN. The injected RBAC fault may not be active."
fi

# ---------------------------------------------------------------------------
# Task 5 - Storage: PV smaller than the PVC request, node label missing.
# ---------------------------------------------------------------------------
info "Task 5: preparing the local volume directory $DATA_DIR on $NODE..."
if [[ "$NODE" == "$(hostname)" || "$NODE" == "$(hostname -s 2>/dev/null || true)" ]]; then
  $SUDO mkdir -p "$DATA_DIR"
else
  timeout 30 ssh -o BatchMode=yes -o ConnectTimeout=5 "$NODE" \
    "sudo mkdir -p '$DATA_DIR'" \
    || die "Could not create $DATA_DIR on $NODE (SSH and passwordless sudo are required)."
fi

info "Task 5: creating PV $PV, PVC data and Deployment writer..."
cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: v1
kind: PersistentVolume
metadata:
  name: $PV
spec:
  capacity:
    storage: 1Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  volumeMode: Filesystem
  local:
    path: $DATA_DIR
  nodeAffinity:
    required:
      nodeSelectorTerms:
        - matchExpressions:
            - key: kubernetes.io/hostname
              operator: In
              values:
                - $NODE
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data
  namespace: cka-me01-storage
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: manual
  resources:
    requests:
      storage: 2Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: writer
  namespace: cka-me01-storage
  labels:
    app: writer
spec:
  replicas: 1
  selector:
    matchLabels:
      app: writer
  template:
    metadata:
      labels:
        app: writer
    spec:
      nodeSelector:
        disk: ssd
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
      containers:
        - name: writer
          image: busybox:1.36
          command: ["sh", "-c", "echo ready > /data/ready; sleep 3600"]
          volumeMounts:
            - name: data
              mountPath: /data
      volumes:
        - name: data
          persistentVolumeClaim:
            claimName: data
YAML

info "Waiting for PVC data and the writer Pod to settle in Pending state..."
pvc_state=""
writer_state=""
for _ in $(seq 1 30); do
  pvc_state=$(kubectl -n "$NS_STORAGE" get pvc data \
    -o jsonpath='{.status.phase}' 2>/dev/null || true)
  writer_state=$(kubectl -n "$NS_STORAGE" get pods -l app=writer \
    -o jsonpath='{.items[0].status.phase}' 2>/dev/null || true)
  if [[ "$pvc_state" == "Pending" && "$writer_state" == "Pending" ]]; then
    break
  fi
  sleep 2
done
[[ "$pvc_state" == "Pending" ]] \
  || die "PVC data should be Pending at this point (got '$pvc_state')."
[[ "$writer_state" == "Pending" ]] \
  || die "writer Pod should be Pending at this point (got '$writer_state')."

# ---------------------------------------------------------------------------
# Task 1 - Probe Pod pinned to the worker that will lose its kubelet.
# The tolerations keep the bare Pod from being evicted while the node is down.
# ---------------------------------------------------------------------------
info "Task 1: creating Pod probe pinned to $NODE..."
cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: v1
kind: Pod
metadata:
  name: probe
  namespace: cka-me01-node
  labels:
    app: probe
spec:
  nodeSelector:
    kubernetes.io/hostname: $NODE
  tolerations:
    - key: node.kubernetes.io/not-ready
      operator: Exists
      effect: NoExecute
      tolerationSeconds: 86400
    - key: node.kubernetes.io/unreachable
      operator: Exists
      effect: NoExecute
      tolerationSeconds: 86400
  containers:
    - name: probe
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
YAML

probe_running() {
  [[ "$(pod_phase "$NS_NODE" probe)" == "Running" ]]
}
wait_until 120 probe_running \
  || die "Pod probe did not become Running before the kubelet fault was injected."

# ---------------------------------------------------------------------------
# Task 2 - Break the kube-scheduler static Pod, then create the Pending Deployment.
# ---------------------------------------------------------------------------
info "Task 2: backing up $SCHED_MANIFEST to $SCHED_BACKUP..."
$SUDO cp "$SCHED_MANIFEST" "$SCHED_BACKUP"

info "Task 2: breaking the scheduler --kubeconfig flag..."
$SUDO sed -i \
  's|--kubeconfig=[^[:space:]"]*|--kubeconfig=/etc/kubernetes/nonexistent-scheduler.conf|' \
  "$SCHED_MANIFEST"

scheduler_ready() {
  local ready
  ready=$(kubectl -n kube-system get pods -l component=kube-scheduler \
    -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
    | grep -c '^True$' || true)
  [[ "${ready:-0}" -ge 1 ]]
}

scheduler_ready_for_fault() { ! scheduler_ready; }

info "Waiting up to 120s for the kube-scheduler static Pod to stop being Ready..."
if scheduler_ready; then
  wait_until 120 scheduler_ready_for_fault \
    || die "The kube-scheduler static Pod did not stop being Ready."
fi
if scheduler_ready; then
  die "The kube-scheduler static Pod is still Ready; the injected fault is not active."
fi

info "Task 2: creating Deployment pending (it stays Pending while the scheduler is down)..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: pending
  namespace: cka-me01-sched
  labels:
    app: pending
spec:
  replicas: 1
  selector:
    matchLabels:
      app: pending
  template:
    metadata:
      labels:
        app: pending
    spec:
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
      containers:
        - name: pending
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML

pending_is_pending() {
  [[ "$(kubectl -n "$NS_SCHED" get pods -l app=pending \
    -o jsonpath='{.items[0].status.phase}' 2>/dev/null)" == "Pending" ]]
}
wait_until 60 pending_is_pending \
  || warn "Deployment pending is not Pending yet; the scheduler fault may not be fully active."

# ---------------------------------------------------------------------------
# Task 1 - Stop and disable kubelet on the worker (inject the fault last).
# ---------------------------------------------------------------------------
info "Task 1: stopping and disabling kubelet on $NODE..."
timeout 30 ssh -o BatchMode=yes -o ConnectTimeout=10 "$NODE" \
  "sudo systemctl disable --now kubelet" \
  || die "Could not stop kubelet on $NODE."

node_not_ready() {
  [[ "$(kubectl get node "$NODE" \
    -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" != "True" ]]
}
info "Waiting up to 180s for $NODE to report NotReady..."
wait_until 180 node_not_ready \
  || die "Node $NODE did not become NotReady within 180s."

info "Scenario ready. Affected worker: $NODE (recorded in node.txt)."
info "Namespaces: $NS_NODE, $NS_SCHED, $NS_SVC, $NS_RBAC, $NS_STORAGE."
