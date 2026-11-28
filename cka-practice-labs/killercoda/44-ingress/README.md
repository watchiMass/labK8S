# Ingress

**Environment: both · ~12 minutes**

> Installs ingress-nginx if no IngressClass exists.

## Lab Requirements

- A working Ingress controller with an IngressClass. `setup.sh` stops if no IngressClass is installed.

## Tasks

1. Expose the existing `echo` Deployment with a Service named `echo-service` in the `echo-sound` namespace, using Service port `8080` and type `NodePort`.
2. Create an Ingress named `echo` in `echo-sound` for `http://example.org/echo`.
3. Set `spec.ingressClassName` to the installed IngressClass.

## Cleanup

```bash
bash reset.sh
```
