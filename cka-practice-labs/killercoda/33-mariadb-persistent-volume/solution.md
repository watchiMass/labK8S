# Solution — Reuse the MariaDB PersistentVolume

## Root cause / approach

Deleting the Deployment and the PVC did not erase the PV: it uses
`persistentVolumeReclaimPolicy: Retain`. Recreating a PVC with the same
characteristics (`ReadWriteOnce`, `250Mi`) and pointing the Deployment back to
it is enough. A PVC without `storageClassName` inherits the default class, the
same one as the PV, so it binds to `mariadb-pv`.

## Steps

```bash
# 1. Recreate the PVC in the mariadb namespace
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mariadb
  namespace: mariadb
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 250Mi
EOF

# 2. Set claimName in the provided manifest
sed -i 's/claimName: ""/claimName: mariadb/' ~/mariadb-deploy.yaml

# 3. Reapply the Deployment and wait for it to be stable
kubectl apply -f ~/mariadb-deploy.yaml
kubectl rollout status deployment/mariadb -n mariadb --timeout=120s
```

## Verification

```bash
bash validate.sh
```

## Notes

- The PV is `Retain`: deleting it does not delete the data, but the PVC must
  match its capacity and access mode to bind.
- The PV is backed by `hostPath` (`/mnt/data/mariadb`): data is local to the
  node that hosted the first Pod. On a multi-node cluster, the Pod must return
  to that node to find its data.
- `reset.sh` deletes the namespace and the PV but intentionally keeps the
  contents of `/mnt/data/mariadb`.
