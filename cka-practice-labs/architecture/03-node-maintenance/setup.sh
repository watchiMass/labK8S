#!/usr/bin/env bash
# Prepares the scenario for the "Worker node maintenance" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a03

# A previous, partially solved run may have left a worker cordoned. Restore
# every worker before recreating the Deployment so this script is safe to
# re-run.
info "Uncordoning any worker left unschedulable by a previous run..."
while IFS= read -r worker; do
  [[ -n "$worker" ]] || continue
  kubectl uncordon "$worker" >/dev/null 2>&1 || true
done < <(worker_nodes)
rm -f "$SCRIPT_DIR/node.txt"

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Creating Deployment web (4 replicas, spread on hostnames)..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: cka-a03
  labels:
    app: web
spec:
  replicas: 4
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      topologySpreadConstraints:
        - maxSkew: 1
          topologyKey: kubernetes.io/hostname
          whenUnsatisfiable: DoNotSchedule
          nodeTaintsPolicy: Honor
          labelSelector:
            matchLabels:
              app: web
      containers:
        - name: web
          image: nginx:1.27-alpine
          ports:
            - name: http
              containerPort: 80
YAML

info "Waiting for Deployment web to become 4/4 Ready..."
wait_deployment "$NS" web 300 \
  || die "Deployment web did not become ready. Check that the workers are Ready and uncordoned: kubectl get nodes"

hosts_web_pod() {
  kubectl -n "$NS" get pods -l app=web \
    --field-selector "spec.nodeName=$1" --no-headers 2>/dev/null | grep -q .
}

# record_worker picks the first Ready worker and records it in node.txt. The
# exercise needs a worker that actually runs a web Pod, so fall back to the
# node list if the first worker hosts none.
NODE=$(record_worker "$SCRIPT_DIR/node.txt") \
  || die "No worker node found; this exercise needs the 3-node Vagrant lab."
info "First Ready worker: $NODE"

if ! hosts_web_pod "$NODE"; then
  info "Worker $NODE runs no web Pod; selecting a worker that does."
  NEW_NODE=""
  while IFS= read -r candidate; do
    [[ -n "$candidate" ]] || continue
    if hosts_web_pod "$candidate"; then
      NEW_NODE="$candidate"
      break
    fi
  done < <(worker_nodes)
  [[ -n "$NEW_NODE" ]] || die "No worker runs a web Pod; cannot continue."
  NODE="$NEW_NODE"
  printf '%s\n' "$NODE" > "$SCRIPT_DIR/node.txt"
fi

info "Scenario ready. Worker to maintain: $NODE (recorded in node.txt)."
info "Deployment web is 4/4 Ready before maintenance."
