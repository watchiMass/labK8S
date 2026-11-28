# Solution — Named port and NodePort Service

## Root cause / approach

The `nodeport-deployment` Deployment does not expose any port in its template
yet. Declare a named `http`/`80`/TCP port, then create a `NodePort` Service
that targets it and sets `nodePort` to `30080`. The `http` name allows the
port to be referenced by name if needed.

## Steps

```bash
# 1. Add the named port to the Deployment container
kubectl -n relative patch deployment nodeport-deployment --type=json -p '[{
  "op": "add",
  "path": "/spec/template/spec/containers/0/ports",
  "value": [{"name": "http", "containerPort": 80, "protocol": "TCP"}]
}]'

# 2. Create the NodePort Service
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Service
metadata:
  name: nodeport-service
  namespace: relative
spec:
  type: NodePort
  selector:
    app: nodeport-deployment
  ports:
  - port: 80
    targetPort: 80
    nodePort: 30080
    protocol: TCP
EOF
```

## Verification

```bash
bash validate.sh
```

## Notes

- The selector reuses the `app=nodeport-deployment` label set by
  `kubectl create deployment` in `setup.sh`.
- The validator requires `type: NodePort`, `port: 80`, `targetPort: 80`,
  `nodePort: 30080`, TCP protocol, and the container port named `http` on 80.
- `nodePort` must be free and within the allowed range (default 30000-32767);
  `30080` fits.
