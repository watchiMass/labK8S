# Solution — List CRDs and document the subject field

## Root cause / approach

A CRD extends the Kubernetes API: its objects are handled with `kubectl` like
native resources, and its schema documentation is available through
`kubectl explain`. No cert-manager controller is needed: this only inspects
the API.

## Steps

```bash
# 1. List all cert-manager CRDs into ~/resources.yaml
kubectl get crd -o name | grep 'cert-manager.io' > ~/resources.yaml

# 2. Extract the documentation for the subject field of the Certificate resource
kubectl explain certificate.spec.subject > ~/subject.yaml

# 3. Inspect the output
cat ~/resources.yaml
cat ~/subject.yaml
```

## Verification

```bash
bash validate.sh
```

## Notes

- `~/resources.yaml` must contain `cert-manager.io` (the `certificates`,
  `issuers`, `clusterissuers`, `orders`, `challenges`, `certificaterequests`
  CRDs...).
- `~/subject.yaml` must mention `Certificate` and `subject`. The
  `kubectl explain` output shows `KIND: Certificate` and `FIELD: subject`.
- If `certificate` is ambiguous on your cluster, specify the API version:
  `kubectl explain certificate.spec.subject --api-version=cert-manager.io/v1`.
- `setup.sh` installs the cert-manager CRDs but not the controller; that is
  enough for this schema exercise.
