# Solution — TLS 1.3 only and local name resolution

## Root cause / approach

NGINX loads the TLS configuration from the `nginx-config` ConfigMap. Remove
`TLSv1.2` from `ssl_protocols` and keep only `TLSv1.3`, then restart the
Deployment to reload the mounted file. The name `ckaquestion.k8s.local` is
resolved locally by adding it to `/etc/hosts`, pointing to the ClusterIP of
the `nginx-service` Service (port 443).

## Steps

```bash
# Run on the control-plane node (base), with sudo for /etc/hosts

# 1. Rewrite the ConfigMap with TLSv1.3 only
kubectl -n nginx-static get configmap nginx-config \
  -o jsonpath='{.data.nginx\.conf}' \
  | sed 's/ssl_protocols TLSv1.2 TLSv1.3;/ssl_protocols TLSv1.3;/' \
  > /tmp/nginx.conf
kubectl -n nginx-static create configmap nginx-config \
  --from-file=nginx.conf=/tmp/nginx.conf --dry-run=client -o yaml \
  | kubectl apply -f -

# 2. Point the name to the Service IP
SERVICE_IP=$(kubectl -n nginx-static get service nginx-service \
  -o jsonpath='{.spec.clusterIP}')
echo "$SERVICE_IP ckaquestion.k8s.local" | sudo tee -a /etc/hosts

# 3. Restart the Deployment to reload the configuration
kubectl -n nginx-static rollout restart deployment/nginx-static
kubectl -n nginx-static rollout status deployment/nginx-static --timeout=120s
```

## Verification

```bash
bash validate.sh
```

## Notes

- Editing `/etc/hosts` is local to the node; that is why the lab runs on
  `base`. `reset.sh` restores the `/etc/hosts` backup and deletes the
  `nginx-static` namespace.
- `rollout restart` is required: the ConfigMap is mounted as a volume, and
  NGINX does not reload the configuration by itself.
- Manual check:
  `curl -vk --tls-max 1.2 https://ckaquestion.k8s.local` must fail, and
  `curl -vk --tlsv1.3 https://ckaquestion.k8s.local` must respond.
