# Gateway API Migration

**Environment: both · ~15 minutes**

> Creates a mock GatewayClass; no controller is required.

An existing web application is exposed by an Ingress named `web`. Migrate that configuration to the Gateway API while keeping HTTPS access and the existing routing rules.

A GatewayClass named `nginx-class` is already installed.

## Tasks

1. Create a Gateway named `web-gateway` with hostname `gateway.web.k8s.local` that keeps the TLS and listener configuration of the Ingress `web`: an HTTPS listener with TLS mode `Terminate` and certificate reference `web-tls`.
2. Create an HTTPRoute named `web-route` with hostname `gateway.web.k8s.local` that keeps the routing rules of the Ingress `web` and routes to `web-service` on port `80`.

`setup.sh` creates a mock `nginx-class` if none exists. It has no controller and does not route real traffic; this lab validates resource configuration only.

## Cleanup

```bash
bash reset.sh
```
