# Exercise 15 — Gateway API: Gateway and HTTPRoute

**Environment: both · ~15 minutes**

> No Gateway controller is required; routes are validated structurally.

## Lab Requirements

- Gateway API CRDs (`gateway.networking.k8s.io/v1`) installed (done by `setup.sh`).
- No Gateway controller is required. If none is installed, `setup.sh` creates the
  `cka-gateway-class` GatewayClass. The route is then validated from its
  specification instead of its data plane.

## Tasks

1. Create a namespace called `exercise-15`.
2. Identify the available GatewayClass.
3. Create a Gateway named `web-gateway` in `exercise-15` that references the GatewayClass and listens on port 80 with protocol `HTTP`.
4. Create a Deployment named `web` with image `nginx:1.28` and 2 replicas.
5. Expose it with a ClusterIP Service named `web-svc` on port 80.
6. Create an HTTPRoute named `web-route` that:
   - References `web-gateway` as its parent.
   - Matches the path prefix `/`.
   - Routes to `web-svc` on port 80.
7. Verify the objects with `kubectl get gateway,httproute -n exercise-15`.
8. Run `bash validate.sh`. If a real controller is installed, also check
   `Programmed: True` on the Gateway and `Accepted: True` on the HTTPRoute.

## Cleanup

```bash
bash reset.sh
```
