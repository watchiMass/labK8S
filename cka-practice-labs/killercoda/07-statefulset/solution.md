# Solution — StatefulSet Deployment

## Root cause / approach

A StatefulSet provides stable names (`mysql-0`, `mysql-1`, ...), ordered startup, and one PVC per replica through `volumeClaimTemplates` (PVC name: `<template>-<statefulset>-<ordinal>`). The headless Service (`clusterIP: None`) provides the DNS identity `mysql-N.mysql.default.svc.cluster.local`.

## Steps

```bash
bash setup.sh   # installs the local-path provisioner (default StorageClass)

cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Service
metadata: {name: mysql, namespace: default}
spec:
  clusterIP: None
  selector: {app: mysql}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: StatefulSet
metadata: {name: mysql, namespace: default}
spec:
  serviceName: mysql
  replicas: 3
  selector: {matchLabels: {app: mysql}}
  template:
    metadata: {labels: {app: mysql}}
    spec:
      containers:
      - name: mysql
        image: nginx:1.28
        ports: [{containerPort: 80}]
        volumeMounts:
        - {name: data, mountPath: /data}
  volumeClaimTemplates:
  - metadata: {name: data}
    spec:
      accessModes: ["ReadWriteOnce"]
      resources: {requests: {storage: 1Gi}}
EOF

kubectl rollout status statefulset/mysql -n default --timeout=180s
```

## Verification

```bash
kubectl get pods -n default -l app=mysql -w   # mysql-0, then mysql-1, then mysql-2
kubectl get pvc -n default
bash validate.sh
```

## Notes

The PVCs are named `data-mysql-0` through `data-mysql-2`. `kubectl delete pod mysql-1` recreates the same ordinal with the same PVC; `kubectl scale statefulset mysql --replicas=1` then `--replicas=3` keeps the PVCs. `reset.sh` deletes the StatefulSet, the Service, and those PVCs. Because `storageClassName` is not set, the default StorageClass (`local-path`) is used.
