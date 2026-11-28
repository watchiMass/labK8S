# Solution — Fix a Service with no endpoints

## Root cause / approach

The `payments` Service was patched with the selector `app=payment` (singular), while the Deployment Pods carry `app=payments` (plural). No Pod matches, so the EndpointSlices stay empty: the Service DNS resolves, but traffic has no destination. The fix belongs on the Service, without touching the Deployment.

## Steps

```bash
kubectl get service payments -n exercise-32 -o yaml
kubectl get pods -n exercise-32 --show-labels
kubectl get endpointslices -n exercise-32 \
  -l kubernetes.io/service-name=payments -o wide

# Align the Service selector with the real Pod labels
kubectl patch service payments -n exercise-32 --type=merge \
  -p '{"spec":{"selector":{"app":"payments"}}}'

# Let the EndpointSlice controller update the backends
sleep 5
kubectl get endpointslices -n exercise-32 \
  -l kubernetes.io/service-name=payments -o wide

kubectl exec netcheck -n exercise-32 -- \
  nslookup payments.exercise-32.svc.cluster.local
kubectl exec netcheck -n exercise-32 -- \
  wget -qO- -T 3 http://payments.exercise-32.svc.cluster.local
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator requires the Deployment to keep `app=payments` in both its selector and template, the Service to select `app=payments`, the EndpointSlices to contain exactly 2 ready addresses, and `netcheck` to receive `Welcome to nginx`.
- Do not change the Deployment labels: that would break its immutable selector and the exercise requirement.
- `EndpointSlice` is the modern source of truth; the legacy `Endpoints` object is derived from it.
