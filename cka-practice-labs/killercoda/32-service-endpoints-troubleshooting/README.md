# Exercise 32 — Troubleshoot a Service with No Endpoints

**Environment: both · ~12 minutes**

Run `bash setup.sh` to create the namespace, the `payments` Deployment and Service, and the `netcheck` test Pod. The Service is intentionally misconfigured.

## Tasks

1. Check the `payments` Service and its EndpointSlices, and find why it has no usable backends.
2. Inspect the Service selector and the Deployment's Pod labels. Fix the Service without changing the Deployment.
3. Confirm the EndpointSlices contain both ready Pod IPs.
4. From `netcheck`, resolve `payments.exercise-32.svc.cluster.local` and make an HTTP request to the Service.

## Verify

```bash
k get endpointslices -n exercise-32 -l kubernetes.io/service-name=payments -o wide
k exec netcheck -n exercise-32 -- nslookup payments.exercise-32.svc.cluster.local
k exec netcheck -n exercise-32 -- wget -qO- -T 3 http://payments.exercise-32.svc.cluster.local
```

## Cleanup

```bash
bash reset.sh
```
