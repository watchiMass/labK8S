#!/usr/bin/env bash
# Prepares the scenario for the "Custom resource and operator" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl

NS=cka-a09
CRD=widgets.example.com
OPERATOR_DIR="$SCRIPT_DIR/operator"

crd_gone() {
  ! kubectl get crd "$CRD" >/dev/null 2>&1
}

# Re-runnable: the CRD is cluster-scoped, so it goes before the namespace.
if kubectl get crd "$CRD" >/dev/null 2>&1; then
  info "Deleting the previous CRD $CRD..."
  kubectl delete crd "$CRD" --timeout=120s >/dev/null 2>&1 || true
  wait_until 120 crd_gone || warn "CRD $CRD is still terminating."
fi

delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Generating the operator bundle in $OPERATOR_DIR..."
rm -rf "$OPERATOR_DIR"
mkdir -p "$OPERATOR_DIR"

cat > "$OPERATOR_DIR/crd.yaml" <<'YAML'
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: widgets.example.com
spec:
  group: example.com
  names:
    kind: Widget
    listKind: WidgetList
    plural: widgets
    singular: widget
  scope: Namespaced
  versions:
    - name: v1
      served: true
      storage: true
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec:
              type: object
              properties:
                message:
                  type: string
YAML

cat > "$OPERATOR_DIR/rbac.yaml" <<'YAML'
apiVersion: v1
kind: ServiceAccount
metadata:
  name: widget-operator
  namespace: cka-a09
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: widget-operator
  namespace: cka-a09
rules:
  - apiGroups: ["example.com"]
    resources: ["widgets"]
    verbs: ["get", "list", "watch"]
  - apiGroups: [""]
    resources: ["configmaps"]
    verbs: ["get", "create", "update", "patch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: widget-operator
  namespace: cka-a09
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: widget-operator
subjects:
  - kind: ServiceAccount
    name: widget-operator
    namespace: cka-a09
YAML

cat > "$OPERATOR_DIR/script-configmap.yaml" <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata:
  name: widget-operator-script
  namespace: cka-a09
data:
  reconcile.sh: |
    #!/bin/sh
    set -u
    NAMESPACE=cka-a09
    while true; do
      names=$(kubectl -n "$NAMESPACE" get widgets.example.com \
        -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null)
      for name in $names; do
        message=$(kubectl -n "$NAMESPACE" get widgets.example.com "$name" \
          -o jsonpath='{.spec.message}' 2>/dev/null)
        kubectl -n "$NAMESPACE" create configmap "widget-$name" \
          --from-literal=message="$message" \
          --dry-run=client -o yaml 2>/dev/null \
          | kubectl -n "$NAMESPACE" apply -f - >/dev/null 2>&1
      done
      sleep 2
    done
YAML

cat > "$OPERATOR_DIR/deployment.yaml" <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: widget-operator
  namespace: cka-a09
  labels:
    app: widget-operator
spec:
  replicas: 1
  selector:
    matchLabels:
      app: widget-operator
  template:
    metadata:
      labels:
        app: widget-operator
    spec:
      serviceAccountName: widget-operator
      containers:
        - name: operator
          image: alpine/k8s:1.36.2
          imagePullPolicy: IfNotPresent
          command: ["/bin/sh", "/opt/operator/reconcile.sh"]
          env:
            - name: HOME
              value: /tmp
          volumeMounts:
            - name: script
              mountPath: /opt/operator
      volumes:
        - name: script
          configMap:
            name: widget-operator-script
YAML

cat > "$OPERATOR_DIR/widget-sample.yaml" <<'YAML'
apiVersion: example.com/v1
kind: Widget
metadata:
  name: sample
  namespace: cka-a09
spec:
  message: hello
YAML

info "Scenario ready. Operator bundle: $OPERATOR_DIR; namespace: $NS."
