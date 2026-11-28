# Solution — Multi-Container Pod with a Native Sidecar

## Root cause / approach

A native sidecar is an `initContainer` with `restartPolicy: Always`: it starts before the main container and keeps running afterwards. Both containers share an `emptyDir` volume to exchange the log file.

## Steps

```bash
kubectl create namespace exercise-02

cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: logger
  namespace: exercise-02
spec:
  initContainers:
  - name: log-agent
    image: busybox:1.36
    restartPolicy: Always
    command: ["sh", "-c", "tail -F /var/log/app/app.log"]
    volumeMounts:
    - name: log-volume
      mountPath: /var/log/app
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "while true; do date >> /var/log/app/app.log; sleep 3; done"]
    volumeMounts:
    - name: log-volume
      mountPath: /var/log/app
  volumes:
  - name: log-volume
    emptyDir: {}
EOF
```

## Verification

```bash
kubectl wait --for=condition=Ready pod/logger -n exercise-02 --timeout=90s
kubectl get pod logger -n exercise-02
kubectl logs logger -n exercise-02 -c log-agent --tail=5
bash validate.sh
```

## Notes

`restartPolicy: Always` on an `initContainer` requires Kubernetes 1.29+ (native sidecar). `tail -F` waits for the file to appear; that is expected, and lines arrive after a few seconds.
