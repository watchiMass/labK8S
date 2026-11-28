#!/usr/bin/env bash
# Prepares the scenario for the "Access denied" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-t09

info "Resetting namespace $NS..."
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Creating the ServiceAccount, Role, RoleBinding and reporter Deployment..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: v1
kind: ServiceAccount
metadata:
  name: report-runner
  namespace: cka-t09
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: cka-t09
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: report-runner-binding
  namespace: cka-t09
subjects:
  - kind: ServiceAccount
    name: report-run
    namespace: cka-t09
roleRef:
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: reporter
  namespace: cka-t09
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
                if kubectl get pods -n cka-t09 -o name; then
                  echo REPORT_OK
                else
                  echo REPORT_FORBIDDEN
                fi
                sleep 5
              done
YAML

info "Waiting for the reporter Pod to start (image pull may take a while)..."
wait_deployment "$NS" reporter 240 \
  || die "Deployment reporter did not become ready. Check image pulls with: kubectl -n $NS get pods"

info "Waiting for the reporter logs to show REPORT_FORBIDDEN..."
deadline=$((SECONDS + 120))
seen=0
while (( SECONDS < deadline )); do
  logs=$(kubectl -n "$NS" logs deployment/reporter --tail=50 2>/dev/null || true)
  if [[ "$logs" == *REPORT_FORBIDDEN* ]]; then
    seen=1
    break
  fi
  sleep 3
done
if [[ "$seen" -ne 1 ]]; then
  die "The reporter did not log REPORT_FORBIDDEN. The injected RBAC fault may not be active."
fi

info "Scenario ready. Work in namespace $NS."
