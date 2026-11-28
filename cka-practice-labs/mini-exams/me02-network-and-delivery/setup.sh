#!/usr/bin/env bash
# Prepares the five tasks of the "Network and delivery" mini-exam.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

need_kubectl
need_cmd timeout

NS_ING=cka-me02-ingress
NS_NET=cka-me02-netpol
NS_GW=cka-me02-gw
NS_HELM=cka-me02-helm
NS_RBAC=cka-me02-rbac
CHART_DIR="$SCRIPT_DIR/chart"
NODEPORT_FILE="$SCRIPT_DIR/nodeport.txt"
NODEIP_FILE="$SCRIPT_DIR/nodeip.txt"

info "Ensuring ingress-nginx, Gateway API CRDs and Helm..."
ensure_ingress_nginx
ensure_gateway_api
ensure_helm
kubectl -n ingress-nginx rollout status deployment/ingress-nginx-controller \
  --timeout=180s >/dev/null \
  || die "The ingress-nginx controller did not become ready."

info "Discovering the ingress HTTP NodePort and a node IP..."
node_port=$(kubectl -n ingress-nginx get service ingress-nginx-controller \
  -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}' 2>/dev/null || true)
[[ -n "$node_port" ]] || die "Could not discover the ingress HTTP NodePort."
printf '%s\n' "$node_port" > "$NODEPORT_FILE"

node=$(controlplane_node)
if [[ -z "$node" ]]; then
  node=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)
fi
[[ -n "$node" ]] || die "No node found."
node_ip=$(node_internal_ip "$node")
[[ -n "$node_ip" ]] || die "Could not discover a node IP."
printf '%s\n' "$node_ip" > "$NODEIP_FILE"

info "Resetting the five namespaces..."
delete_namespaces "$NS_ING" "$NS_NET" "$NS_GW" "$NS_HELM" "$NS_RBAC"
for ns in "$NS_ING" "$NS_NET" "$NS_GW" "$NS_HELM" "$NS_RBAC"; do
  kubectl create namespace "$ns" >/dev/null
done

info "Task 1: creating the Ingress workloads and the client Pod..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app-a
  namespace: cka-me02-ingress
  labels:
    app: app-a
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app-a
  template:
    metadata:
      labels:
        app: app-a
    spec:
      containers:
        - name: app
          image: hashicorp/http-echo:1.0
          args: ["-listen=:5678", "-text=app-a"]
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: app-a
  namespace: cka-me02-ingress
spec:
  selector:
    app: app-a
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app-b
  namespace: cka-me02-ingress
  labels:
    app: app-b
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app-b
  template:
    metadata:
      labels:
        app: app-b
    spec:
      containers:
        - name: app
          image: hashicorp/http-echo:1.0
          args: ["-listen=:5678", "-text=app-b"]
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: app-b
  namespace: cka-me02-ingress
spec:
  selector:
    app: app-b
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  namespace: cka-me02-ingress
  labels:
    app: client
spec:
  containers:
    - name: client
      image: curlimages/curl:8.10.1
      command: ["sh", "-c", "sleep 3600"]
YAML

info "Task 2: creating the NetworkPolicy workloads and default-deny..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: cka-me02-netpol
  labels:
    app: api
spec:
  replicas: 1
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
    spec:
      containers:
        - name: api
          image: hashicorp/http-echo:1.0
          args: ["-listen=:5678", "-text=api"]
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: api
  namespace: cka-me02-netpol
spec:
  selector:
    app: api
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: v1
kind: Pod
metadata:
  name: allowed
  namespace: cka-me02-netpol
  labels:
    role: client
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: v1
kind: Pod
metadata:
  name: denied
  namespace: cka-me02-netpol
  labels:
    role: other
spec:
  containers:
    - name: client
      image: busybox:1.36
      command: ["sh", "-c", "sleep 3600"]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: cka-me02-netpol
spec:
  podSelector: {}
  policyTypes:
    - Ingress
  ingress: []
YAML

info "Task 3: creating the Gateway API workloads and Gateway edge..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: stable
  namespace: cka-me02-gw
  labels:
    app: stable
spec:
  replicas: 1
  selector:
    matchLabels:
      app: stable
  template:
    metadata:
      labels:
        app: stable
    spec:
      containers:
        - name: app
          image: hashicorp/http-echo:1.0
          args: ["-listen=:5678", "-text=stable"]
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: stable
  namespace: cka-me02-gw
spec:
  selector:
    app: stable
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: canary
  namespace: cka-me02-gw
  labels:
    app: canary
spec:
  replicas: 1
  selector:
    matchLabels:
      app: canary
  template:
    metadata:
      labels:
        app: canary
    spec:
      containers:
        - name: app
          image: hashicorp/http-echo:1.0
          args: ["-listen=:5678", "-text=canary"]
          ports:
            - name: http
              containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: canary
  namespace: cka-me02-gw
spec:
  selector:
    app: canary
  ports:
    - name: http
      port: 80
      targetPort: 5678
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: edge
  namespace: cka-me02-gw
spec:
  gatewayClassName: example
  listeners:
    - name: http
      protocol: HTTP
      port: 80
YAML

info "Task 5: creating the RBAC ServiceAccount and protected objects..."
cat <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: v1
kind: ServiceAccount
metadata:
  name: metrics-reader
  namespace: cka-me02-rbac
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: metrics-config
  namespace: cka-me02-rbac
data:
  interval: 30s
---
apiVersion: v1
kind: Secret
metadata:
  name: metrics-secret
  namespace: cka-me02-rbac
type: Opaque
stringData:
  token: not-for-the-reader
YAML

info "Task 4: generating the Helm chart..."
rm -rf "$CHART_DIR"
mkdir -p "$CHART_DIR/templates"
cat > "$CHART_DIR/Chart.yaml" <<'YAML'
apiVersion: v2
name: storefront
description: Mini-exam chart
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
helm template storefront "$CHART_DIR" >/dev/null \
  || die "The generated Helm chart is invalid."

info "Waiting for the Deployments and test Pods (image pull may take a while)..."
for pair in \
  "$NS_ING:app-a" "$NS_ING:app-b" "$NS_NET:api" \
  "$NS_GW:stable" "$NS_GW:canary"; do
  ns="${pair%%:*}"
  name="${pair##*:}"
  wait_deployment "$ns" "$name" 300 \
    || die "Deployment $ns/$name did not become ready."
done
for pair in \
  "$NS_ING:client" "$NS_NET:allowed" "$NS_NET:denied"; do
  ns="${pair%%:*}"
  name="${pair##*:}"
  kubectl -n "$ns" wait --for=condition=Ready "pod/$name" --timeout=180s >/dev/null \
    || die "Pod $ns/$name did not become ready."
done

info "Scenario ready."
info "Ingress HTTP NodePort: $node_port; node IP: $node_ip."
info "Namespaces: $NS_ING, $NS_NET, $NS_GW, $NS_HELM, $NS_RBAC."
info "Helm chart: $CHART_DIR."
