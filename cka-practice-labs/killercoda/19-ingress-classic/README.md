# Exercise 19 — Classic Ingress

**Environment: both · ~15 minutes**

> Installs ingress-nginx if no IngressClass exists.

## Lab Requirements

- An Ingress controller installed, with an IngressClass available in the cluster.

## Tasks

1. Create a namespace called `exercise-19`.
2. Create two Deployments, both using image `nginx:1.28` with 2 replicas:
   - `web-app`, serving on port 80.
   - `api-app`, serving on port 80.
3. Expose `web-app` with a ClusterIP Service named `web-service` on port 80, targeting port 80.
4. Expose `api-app` with a ClusterIP Service named `api-service` on port 8080, targeting port 80.
5. Create an Ingress named `app-ingress` with `pathType: Prefix` that routes:
   - `/` to `web-service:80`.
   - `/api` to `api-service:8080`.
6. Set `spec.ingressClassName` to the installed IngressClass.
7. Verify the Ingress rules with `kubectl describe ingress`. An ADDRESS is assigned only when an Ingress controller is installed.

## Cleanup

```bash
bash reset.sh
```
