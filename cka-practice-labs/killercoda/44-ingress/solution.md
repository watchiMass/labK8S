# Solution — Expose echo as NodePort and through Ingress

## Root cause / approach

The `echo` Deployment listens on port 8080. A `NodePort` Service (port 8080)
is needed, then an Ingress whose `ingressClassName` references the class
actually installed by the ingress-nginx controller. Without
`ingressClassName`, the Ingress would not be served.

## Steps

```bash
# 1. Get the installed IngressClass
IC=$(kubectl get ingressclass -o jsonpath='{.items[0].metadata.name}')
echo "IngressClass: $IC"

# 2. Expose the echo Deployment as NodePort on port 8080
kubectl -n echo-sound expose deployment echo \
  --name=echo-service --port=8080 --target-port=8080 --type=NodePort

# 3. Create the Ingress for example.org/echo
cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: echo
  namespace: echo-sound
spec:
  ingressClassName: $IC
  rules:
  - host: example.org
    http:
      paths:
      - path: /echo
        pathType: Prefix
        backend:
          service:
            name: echo-service
            port:
              number: 8080
EOF
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator requires a `NodePort` Service with `port: 8080`, TCP protocol,
  and an allocated `nodePort`, then an `echo` Ingress whose class exists and
  maps `example.org` to the `/echo` path.
- Check available classes with `kubectl get ingressclass`; `setup.sh` installs
  ingress-nginx if no class exists.
- `reset.sh` deletes the `echo-sound` namespace, hence the Deployment, the
  Service, and the Ingress.
