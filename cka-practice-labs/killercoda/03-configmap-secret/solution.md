# Solution — ConfigMap and Secret

## Root cause / approach

A ConfigMap stores non-sensitive key/value pairs; a Secret stores sensitive data (base64-encoded). Both can be injected as environment variables or as files through a volume.

## Steps

```bash
kubectl create namespace exercise-03
kubectl create configmap app-config -n exercise-03 \
  --from-literal=APP_MODE=production \
  --from-literal=LOG_LEVEL=debug
kubectl create secret generic db-creds -n exercise-03 \
  --from-literal=DB_USER=admin \
  --from-literal='DB_PASS=s3cretP@ss'

cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: app
  namespace: exercise-03
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
    envFrom:
    - configMapRef:
        name: app-config
    - secretRef:
        name: db-creds
    volumeMounts:
    - name: config
      mountPath: /etc/config
  volumes:
  - name: config
    configMap:
      name: app-config
EOF
```

## Verification

```bash
kubectl wait --for=condition=Ready pod/app -n exercise-03 --timeout=90s
kubectl exec app -n exercise-03 -- printenv APP_MODE LOG_LEVEL DB_USER DB_PASS
kubectl exec app -n exercise-03 -- ls /etc/config
bash validate.sh
```

## Notes

`envFrom` exposes every key from both objects as environment variables. The ConfigMap volume mounts each key as a file under `/etc/config`. The password contains `@`, hence the single quotes around `DB_PASS=...`.
