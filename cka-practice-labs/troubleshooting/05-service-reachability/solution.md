# Solution — Service reachability

> Read this after attempting the exercise.

## Symptom

The `client` Pod cannot reach `http://web.cka-t05.svc.cluster.local/`. The `web`
Pods are however `Running` and `Ready`.

## Diagnosis

### 1. Does the Service exist and does it have endpoints?

```bash
kubectl -n cka-t05 get service web -o wide
kubectl -n cka-t05 get endpointslices -l kubernetes.io/service-name=web
kubectl -n cka-t05 describe service web
```

`Endpoints: <none>` and an empty EndpointSlice indicate that the Service does not
select any Pod.

### 2. Compare the Service selector with the Pod labels

```bash
kubectl -n cka-t05 get service web -o jsonpath='{.spec.selector}'; echo
kubectl -n cka-t05 get pods --show-labels
```

The Service selects `app=web-frontend`, whereas the Pods carry `app=web`. This is the **first
fault**: the selector does not match any Pod, so the EndpointSlice remains empty and
kube-proxy installs no rule towards the Pods.

### 3. Check the port once the endpoints are present

After fixing the selector, the Service does publish two addresses, but the
connection still fails. Compare:

```bash
kubectl -n cka-t05 get service web -o jsonpath='{.spec.ports[0]}'; echo
kubectl -n cka-t05 get deployment web \
  -o jsonpath='{.spec.template.spec.containers[0].ports[0]}'; echo
```

The Service uses `targetPort: 8080` whereas nginx listens on port 80
(`containerPort: 80`). This is the **second fault**: traffic is directed to a
closed port on the Pod.

## Fix

Fix the Service only (the Deployment and its Pods are healthy):

```bash
kubectl -n cka-t05 patch service web --type=merge -p '
spec:
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
'
```

Or by editing the object:

```bash
kubectl -n cka-t05 edit service web
```

Expected result:

```yaml
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
```

The `clusterIP` must not change: it is recorded in `clusterip.txt` at
the time of `setup.sh` and the validator checks it.

## Verification

```bash
kubectl -n cka-t05 get endpointslices -l kubernetes.io/service-name=web
kubectl -n cka-t05 exec client -- \
  curl -fsS http://web.cka-t05.svc.cluster.local/
```

The `curl` command must return the nginx home page (HTTP 200). In the
validator, both Pods must appear as *ready* endpoints.

## Why this is realistic

- A label change on the Deployment (or a typo in the
  Service selector) silently breaks the endpoints: the Service remains
  a valid `ClusterIP`, but `Endpoints: <none>`.
- A wrong `targetPort` produces exactly the same symptom from the user's
  perspective (timeout / connection refused) even with correct endpoints. You must therefore
  check the **selector** then the **targetPort**.
- `kubectl get endpoints` is deprecated; EndpointSlices are the source of
  truth in recent versions, and that is what the validator consults.
- Modifying the Pod labels to match the Service selector
  "would repair" the endpoints, but would break the Deployment and other
  consumers; this is forbidden by the task statement and the validator checks that the
  Deployment has not moved.
