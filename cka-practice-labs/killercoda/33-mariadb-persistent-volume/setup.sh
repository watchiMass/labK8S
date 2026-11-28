#!/bin/bash
set -e
STATE_DIR="${CKA_STATE_DIR:-$HOME/.cka-labs}"
mkdir -p "$STATE_DIR"

MARKER=${STATE_DIR}/cka-prep-33-mariadb-setup
DEPLOYMENT_FILE="$HOME/mariadb-deploy.yaml"
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
need_kubectl
ensure_local_path
if kubectl get namespace mariadb >/dev/null 2>&1 || kubectl get pv mariadb-pv >/dev/null 2>&1 || [[ -e "$MARKER" || -e "$DEPLOYMENT_FILE" ]]; then
  echo "Namespace, PV, deployment file, or setup marker already exists; refusing to overwrite." >&2
  exit 1
fi
STORAGE_CLASS="$(kubectl get storageclass -o json | python3 -c 'import json,sys; items=json.load(sys.stdin)["items"]; print(next((x["metadata"]["name"] for x in items if x["metadata"].get("annotations",{}).get("storageclass.kubernetes.io/is-default-class")=="true"),""))')"
if [[ -z "$STORAGE_CLASS" ]]; then
  echo "A default StorageClass is required by this lab." >&2
  exit 1
fi
if [[ -d /mnt/data/mariadb ]] && find /mnt/data/mariadb -mindepth 1 -maxdepth 1 -print -quit | grep -q .; then
  echo "/mnt/data/mariadb contains data; refusing to reuse this hostPath." >&2
  exit 1
fi
touch "$MARKER"

echo "🔹 Creating namespace..."
kubectl create ns mariadb

echo "🔹 Creating PersistentVolume..."
kubectl apply -f - <<EOF
apiVersion: v1
kind: PersistentVolume
metadata:
  name: mariadb-pv
  labels:
    app: mariadb
spec:
  capacity:
    storage: 250Mi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: ${STORAGE_CLASS}
  hostPath:
    path: /mnt/data/mariadb
    type: DirectoryOrCreate
EOF

echo "🔹 Creating initial PVC..."
kubectl apply -f - <<EOF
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

echo "🔹 Creating initial MariaDB Deployment..."
cat <<EOF > "$DEPLOYMENT_FILE"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mariadb
  namespace: mariadb
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mariadb
  template:
    metadata:
      labels:
        app: mariadb
    spec:
      containers:
      - name: mariadb
        image: mariadb:10.6
        env:
        - name: MYSQL_ROOT_PASSWORD
          value: rootpass
        volumeMounts:
        - name: mariadb-storage
          mountPath: /var/lib/mysql
      volumes:
      - name: mariadb-storage
        persistentVolumeClaim:
          claimName: mariadb
EOF

kubectl apply -f ~/mariadb-deploy.yaml

echo "🔹 Waiting for MariaDB pod to start..."
kubectl wait --for=condition=Available deployment/mariadb -n mariadb --timeout=120s

echo "🔹 Simulating accidental deletion of Deployment and PVC..."
kubectl delete deployment mariadb -n mariadb --ignore-not-found
kubectl delete pvc mariadb -n mariadb --ignore-not-found

echo "🔹 Resetting PV for reuse (clearing any stale claimRef)..."
claim_ref=$(kubectl get pv mariadb-pv -o jsonpath='{.spec.claimRef.name}' 2>/dev/null || true)
if [ -n "$claim_ref" ]; then
  kubectl patch pv mariadb-pv --type=json -p '[{"op":"remove","path":"/spec/claimRef"}]'
fi

# Refresh the deployment manifest for practice: claimName intentionally left blank
cat <<'EOF' > "$DEPLOYMENT_FILE"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mariadb
  namespace: mariadb
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mariadb
  template:
    metadata:
      labels:
        app: mariadb
    spec:
      containers:
      - name: mariadb
        image: mariadb:10.6
        env:
        - name: MYSQL_ROOT_PASSWORD
          value: rootpass
        volumeMounts:
        - name: mariadb-storage
          mountPath: /var/lib/mysql
      volumes:
      - name: mariadb-storage
        persistentVolumeClaim:
          claimName: ""
EOF

echo "✅ Lab setup complete!"
echo "   - PV retained and ready for reuse"
echo "   - Namespace: mariadb"
echo "   - Task: recreate PVC and deployment reusing existing PV (fill claimName in $DEPLOYMENT_FILE)"
