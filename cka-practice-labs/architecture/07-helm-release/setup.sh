#!/usr/bin/env bash
# Prepares the scenario for the "Helm release lifecycle" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
ensure_helm

NS=cka-a07
CHART_DIR="$SCRIPT_DIR/chart"

# Re-runnable: remove any previous release, then the namespace, then rebuild
# the chart from scratch.
if helm -n "$NS" status storefront >/dev/null 2>&1; then
  info "Uninstalling the previous storefront release..."
  helm -n "$NS" uninstall storefront >/dev/null 2>&1 || true
fi
delete_namespaces "$NS"
kubectl create namespace "$NS" >/dev/null

info "Generating the storefront chart in $CHART_DIR..."
rm -rf "$CHART_DIR"
mkdir -p "$CHART_DIR/templates"

cat > "$CHART_DIR/Chart.yaml" <<'YAML'
apiVersion: v2
name: storefront
description: Minimal frontend chart used by the CKA practice lab
type: application
version: 0.1.0
appVersion: "1.27"
YAML

cat > "$CHART_DIR/values.yaml" <<'YAML'
replicaCount: 1

image:
  repository: nginx
  tag: 1.27-alpine
  pullPolicy: IfNotPresent

service:
  type: ClusterIP
  port: 80
YAML

cat > "$CHART_DIR/templates/deployment.yaml" <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ .Release.Name }}
  labels:
    app.kubernetes.io/name: storefront
    app.kubernetes.io/instance: {{ .Release.Name }}
spec:
  replicas: {{ .Values.replicaCount }}
  selector:
    matchLabels:
      app.kubernetes.io/name: storefront
      app.kubernetes.io/instance: {{ .Release.Name }}
  template:
    metadata:
      labels:
        app.kubernetes.io/name: storefront
        app.kubernetes.io/instance: {{ .Release.Name }}
    spec:
      containers:
        - name: web
          image: "{{ .Values.image.repository }}:{{ .Values.image.tag }}"
          imagePullPolicy: {{ .Values.image.pullPolicy }}
          ports:
            - name: http
              containerPort: 80
YAML

cat > "$CHART_DIR/templates/service.yaml" <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: {{ .Release.Name }}
  labels:
    app.kubernetes.io/name: storefront
    app.kubernetes.io/instance: {{ .Release.Name }}
spec:
  type: {{ .Values.service.type }}
  selector:
    app.kubernetes.io/name: storefront
    app.kubernetes.io/instance: {{ .Release.Name }}
  ports:
    - name: http
      port: {{ .Values.service.port }}
      targetPort: http
YAML

info "Checking that the generated chart renders..."
helm template storefront "$CHART_DIR" >/dev/null \
  || die "The generated Helm chart in $CHART_DIR is invalid."

info "Scenario ready. Chart directory: $CHART_DIR; namespace: $NS."
