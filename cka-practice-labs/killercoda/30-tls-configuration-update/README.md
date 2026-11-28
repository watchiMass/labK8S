# Exercise 30 — TLS Configuration Update

**Environment: both · ~15 minutes**

## Lab Requirements

- A disposable cluster with `kubectl`, `openssl`, and `curl`.
- Run `bash setup.sh` to create the `exercise-30` namespace, the NGINX Deployment, the Service, the TLS Secret, and the ConfigMap.
- The initial NGINX configuration accepts TLS 1.3 only.

## Tasks

1. Inspect the `tls-config` ConfigMap in `exercise-30`.
2. Change `nginx.conf` so NGINX accepts both TLS 1.2 and TLS 1.3.
3. Restart the `tls-web` Deployment so NGINX loads the updated configuration.
4. Verify the Deployment is Ready and both protocol versions work.

## Verify

Start a local tunnel:

```bash
kubectl port-forward -n exercise-30 service/tls-service 18443:443
```

In another terminal:

```bash
curl -k --tlsv1.2 --tls-max 1.2 https://127.0.0.1:18443/
curl -k --tlsv1.3 --tls-max 1.3 https://127.0.0.1:18443/
```

Both requests must return `TLS configuration exercise`.

## Cleanup

```bash
bash reset.sh
```
