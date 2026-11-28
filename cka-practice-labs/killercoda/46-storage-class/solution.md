# Solution — Create the default local-storage StorageClass

## Root cause / approach

A StorageClass describes the provisioner and the volume binding strategy.
`WaitForFirstConsumer` delays volume creation until a Pod uses it, which suits
local storage. To be used by default, it needs the
`storageclass.kubernetes.io/is-default-class: "true"` annotation, and only one
class may carry that annotation.

## Steps

```bash
# 1. Create the StorageClass without marking it default
cat <<'EOF' | kubectl apply -f -
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: local-storage
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
EOF

# 2. Mark it as default
kubectl patch storageclass local-storage -p \
  '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'

# 3. Remove the default annotation from the other StorageClasses
for sc in $(kubectl get storageclass -o jsonpath='{.items[*].metadata.name}'); do
  [ "$sc" = "local-storage" ] && continue
  kubectl annotate storageclass "$sc" \
    storageclass.kubernetes.io/is-default-class- 2>/dev/null || true
done
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator checks the provisioner, `WaitForFirstConsumer`, the default
  annotation, and that there is **only one** default StorageClass.
- `setup.sh` installs the local-path provisioner if the cluster has no
  StorageClass; its `local-path` class may be marked default, and step 3
  removes that annotation.
- Do not modify any existing Deployments or PVCs: only the StorageClass
  definitions change.
