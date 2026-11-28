# Solution — Enable TLS 1.2 and TLS 1.3 in NGINX

## Root cause / approach

The `tls-config` ConfigMap contains an `nginx.conf` with `ssl_protocols TLSv1.3;`. NGINX therefore rejects TLS 1.2 clients. The file is mounted via `subPath`, so updating the ConfigMap does not refresh the file inside the container: the Deployment must be restarted. The validator requires TLSv1.2 and TLSv1.3 and no obsolete protocol.

## Steps

```bash
kubectl get configmap tls-config -n exercise-30 \
  -o jsonpath='{.data.nginx\.conf}'

# Replace the ssl_protocols line and reapply the ConfigMap
kubectl get configmap tls-config -n exercise-30 \
  -o jsonpath='{.data.nginx\.conf}' \
  | sed 's/ssl_protocols TLSv1.3;/ssl_protocols TLSv1.2 TLSv1.3;/' > /tmp/nginx.conf

kubectl create configmap tls-config -n exercise-30 \
  --from-file=nginx.conf=/tmp/nginx.conf \
  --dry-run=client -o yaml | kubectl apply -f -

# The subPath mount does not refresh: restart NGINX
kubectl rollout restart deployment/tls-web -n exercise-30
kubectl rollout status deployment/tls-web -n exercise-30 --timeout=120s
```

## Verification

```bash
bash validate.sh

# Manual check: stop this port-forward before running validate.sh again
kubectl port-forward -n exercise-30 service/tls-service 18443:443
curl -k --tlsv1.2 --tls-max 1.2 https://127.0.0.1:18443/
curl -k --tlsv1.3 --tls-max 1.3 https://127.0.0.1:18443/
```

Both requests must return `TLS configuration exercise`.

## Notes

- `validate.sh` opens its own port-forward on `18443` (or `$PORT`). Stop the manual port-forward before running it, otherwise the port is already in use.
- `reset.sh` deletes the `exercise-30` namespace.
