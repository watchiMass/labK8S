# Solution — Gateway route

> Read this after attempting the exercise.

## Symptom

The `edge` Gateway exists, the `stable` and `canary` Services respond, but
no route directs traffic to them: there is no `HTTPRoute` object. Since no
Gateway controller is installed, there is no data plane anyway; the fix
consists of expressing the correct routing specification.

## Diagnosis

### 1. Verify the Gateway and its listeners

```bash
kubectl -n cka-n07 get gateway edge -o wide
kubectl -n cka-n07 get gateway edge -o yaml
```

The `edge` Gateway uses `gatewayClassName: example` and has an `http` listener
on port 80. The listener name and section matter: an
`HTTPRoute` attaches to it via `parentRefs[].sectionName`.

### 2. Verify the existing routes

```bash
kubectl -n cka-n07 get httproute
kubectl -n cka-n07 get httproute split -o yaml
```

`split` is missing. Without a route, the Gateway has no rule to apply.

### 3. Verify the backend Services

```bash
kubectl -n cka-n07 get service stable canary
kubectl -n cka-n07 get endpointslices -l kubernetes.io/service-name=stable
kubectl -n cka-n07 get endpointslices -l kubernetes.io/service-name=canary
```

Both Services exist and expose port 80 (target 5678). An `HTTPRoute`
always references the **Service port** in `backendRefs[].port` (here 80).

## Fix

Create `HTTPRoute split` with two ordered rules: the most specific rule
(`/canary`) first, then the general rule (`/`).

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: split
  namespace: cka-n07
spec:
  parentRefs:
    - name: edge
      sectionName: http
  hostnames:
    - app.example.com
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /canary
      backendRefs:
        - name: canary
          port: 80
          weight: 100
    - matches:
        - path:
            type: PathPrefix
            value: /
      backendRefs:
        - name: stable
          port: 80
          weight: 90
        - name: canary
          port: 80
          weight: 10
```

```bash
kubectl apply -f split.yaml
```

Key points:

- `parentRefs` attaches the route to the `edge` Gateway. Without `sectionName: http`,
  the route would target all compatible listeners of the Gateway; here we
  explicitly target the HTTP listener.
- `hostnames` restricts the route to `app.example.com`. A request with another
  `Host` header would not be handled by this route.
- `matches[].path.type: PathPrefix` matches all paths
  starting with the value, for example `/canary` and `/canary/v2`. It is also
  the default type.
- Rule order matters: the first matching rule wins. `/canary`
  must therefore come before `/`, otherwise the general rule would also capture
  the canary.
- `weight` is relative: `90` and `10` give 90% / 10%. An omitted weight is
  `1`; a single reference at `100` (or without a weight) sends 100% of traffic.
- The `backendRefs[].port` reference the Service port (80), not the container
  port (5678): the translation to 5678 is done by the Service.

## Verification

```bash
kubectl -n cka-n07 get httproute split -o yaml

kubectl -n cka-n07 get httproute split \
  -o jsonpath='{range .spec.rules[*]}{.matches[0].path.value}{" -> "}{range .backendRefs[*]}{.name}{":"}{.weight}{" "}{end}{"\n"}{end}'
```

Expected result:

```text
/canary -> canary:100
/ -> stable:90 canary:10
```

Additional checks:

```bash
kubectl -n cka-n07 get httproute split \
  -o jsonpath='{.spec.parentRefs[0].name}:{.spec.parentRefs[0].sectionName}{"\n"}'
kubectl -n cka-n07 get httproute split -o jsonpath='{.spec.hostnames[*]}{"\n"}'
```

Without a controller, `status.parents` may remain empty and no address is
published on the Gateway. This is normal: the validator inspects the route
specification, not a nonexistent data plane.

## Why this is realistic

- The Gateway API separates infrastructure (Gateway, managed by the platform
  team or a controller) from application rules (HTTPRoute, managed by the
  application team). Knowing how to attach a route to a specific listener with
  `sectionName` is essential.
- The order and specificity of path matches are a classic source of
  misrouting (a `/` placed before `/canary` captures everything).
- `backendRefs` weights enable a progressive rollout (canary
  release) without touching the Services.
