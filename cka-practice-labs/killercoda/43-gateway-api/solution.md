# Solution — Migrate the web Ingress to Gateway API

## Root cause / approach

The Gateway API replaces the Ingress with two objects: a `Gateway` (listener,
TLS, controller class) and an `HTTPRoute` (host and backends). The
`nginx-class` class is provided by `setup.sh`; no controller is needed,
because validation is structural.

## Steps

```bash
# 1. Gateway with an HTTPS listener and TLS termination
cat <<'EOF' | kubectl apply -f -
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: web-gateway
spec:
  gatewayClassName: nginx-class
  listeners:
  - name: https
    hostname: gateway.web.k8s.local
    port: 443
    protocol: HTTPS
    tls:
      mode: Terminate
      certificateRefs:
      - name: web-tls
EOF

# 2. HTTPRoute reusing the host and backend of the Ingress
cat <<'EOF' | kubectl apply -f -
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: web-route
spec:
  parentRefs:
  - name: web-gateway
  hostnames:
  - gateway.web.k8s.local
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: web-service
      port: 80
EOF
```

## Verification

```bash
bash validate.sh
```

## Notes

- The `Gateway` and `HTTPRoute` live in the `default` namespace, like the
  `web-tls` Secret and the `web-service` Service created by `setup.sh`.
- The listener must expose `hostname: gateway.web.k8s.local` and
  `tls.mode: Terminate` with `certificateRefs[].name: web-tls`.
- Validation is structural: without a controller, `status` will not be
  populated and no real traffic is routed.
