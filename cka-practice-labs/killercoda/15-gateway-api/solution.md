# Solution — Gateway API: Gateway and HTTPRoute

## Root cause / approach

A GatewayClass defines the implementation; a Gateway opens listeners (port, protocol); an HTTPRoute attaches a Service to the Gateway through `parentRefs`. Without a controller, the objects remain valid and are checked structurally.

## Steps

```bash
kubectl create namespace exercise-15
GWCLASS=$(kubectl get gatewayclass -o jsonpath='{.items[0].metadata.name}')

cat <<EOF | kubectl apply -f -
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: web-gateway, namespace: exercise-15}
spec:
  gatewayClassName: ${GWCLASS}
  listeners: [{name: http, port: 80, protocol: HTTP}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: exercise-15}
spec:
  replicas: 2
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      containers:
      - name: web
        image: nginx:1.28
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: web-svc, namespace: exercise-15}
spec:
  selector: {app: web}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: web-route, namespace: exercise-15}
spec:
  parentRefs: [{name: web-gateway}]
  rules:
  - matches: [{path: {type: PathPrefix, value: /}}]
    backendRefs: [{name: web-svc, port: 80}]
EOF

kubectl rollout status deployment/web -n exercise-15
```

## Verification

```bash
kubectl get gateway,httproute -n exercise-15
kubectl get deployment,service -n exercise-15
bash validate.sh
```

## Notes

- `setup.sh` installs the Gateway API CRDs and creates the `cka-gateway-class` GatewayClass only if no GatewayClass exists; `GWCLASS` therefore picks the available class.
- No controller is required: do not wait for `Programmed: True` or `Accepted: True`. Validation is structural (classes, listeners, parentRefs, matches, backendRefs).
- `reset.sh` deletes the namespace and, if `setup.sh` created it, the `cka-gateway-class` GatewayClass.
