# Solution — Static Pod

## Root cause / approach

The kubelet watches its `staticPodPath` and creates by itself any Pod whose manifest it finds there. The name becomes `static-web-<node>`. Deleting the Pod with `kubectl` is pointless (the kubelet recreates it): remove the file instead.

## Steps

On the control-plane (`base`):
```bash
bash setup.sh   # checks the staticPodPath directory

MANIFEST_DIR=$(sudo grep -E '^staticPodPath:' /var/lib/kubelet/config.yaml \
  | awk '{print $2}' | tr -d '"')
MANIFEST_DIR=${MANIFEST_DIR:-/etc/kubernetes/manifests}

cat > /tmp/static-web.yaml <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: static-web
  labels:
    app: static-web
spec:
  containers:
  - name: web
    image: nginx:1.27
    ports:
    - containerPort: 80
EOF
sudo cp /tmp/static-web.yaml "$MANIFEST_DIR/static-web.yaml"

NODE=$(kubectl get nodes -l node-role.kubernetes.io/control-plane \
  -o jsonpath='{.items[0].metadata.name}')
kubectl get pod "static-web-$NODE" -n default
```

Test deletion and recreation:
```bash
kubectl delete pod "static-web-$NODE" -n default   # kubelet recreates it
kubectl get pod "static-web-$NODE" -n default

sudo rm "$MANIFEST_DIR/static-web.yaml"            # the Pod disappears
sudo cp /tmp/static-web.yaml "$MANIFEST_DIR/static-web.yaml"   # it comes back
```

## Verification

```bash
NODE=$(kubectl get nodes -l node-role.kubernetes.io/control-plane \
  -o jsonpath='{.items[0].metadata.name}')
kubectl wait --for=condition=Ready "pod/static-web-$NODE" -n default --timeout=120s
kubectl get pods -A | grep static-web
bash validate.sh
```

## Notes

- Run on the control-plane: the manifest must be in the local kubelet's `staticPodPath` (`/etc/kubernetes/manifests` by default).
- The Pod visible through `kubectl` is the mirror pod; its name is suffixed with the node name.
- `reset.sh` deletes `/etc/kubernetes/manifests/static-web.yaml` only if the marker created by `setup.sh` exists.
