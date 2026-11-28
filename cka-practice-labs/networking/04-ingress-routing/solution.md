# Solution — Ingress Routing

> Read this after attempting the exercise.

## Symptom

No Ingress exists in `cka-n04`. The `app-a` and `app-b` Services
respond inside the cluster, but a request to the controller:

```bash
node_ip=$(cat nodeip.txt)
node_port=$(cat nodeport.txt)
kubectl -n cka-n04 exec client -- \
  curl -sS -H 'Host: apps.example.com' "http://${node_ip}:${node_port}/a"
```

returns a `404 Not Found` page from the ingress-nginx default backend. The
controller is reachable (otherwise the connection would be refused), but it has
no rule for the host `apps.example.com` and the paths `/a` and `/b`.

## Diagnosis

### 1. Verify the controller and its exposure

```bash
kubectl -n ingress-nginx get deployment,pods,service
kubectl -n ingress-nginx get service ingress-nginx-controller -o yaml
```

The `ingress-nginx-controller` Deployment is `Available`, and the `NodePort`
Service exposes HTTP port 80 on a NodePort (for example `30xxx`). It is
this NodePort that the `nodeport.txt` file contains.

```bash
kubectl get nodes -o wide
cat nodeip.txt
```

The IP in the file is a node's InternalIP: the NodePort is open on all
nodes, so any reachable node will do.

### 2. Verify the backends

```bash
kubectl -n cka-n04 get deployments,services,endpointslices
kubectl -n cka-n04 get endpointslices -l kubernetes.io/service-name=app-a
kubectl -n cka-n04 get endpointslices -l kubernetes.io/service-name=app-b
```

Both Services have a port 80 that targets the `http-echo` Pods' port 5678,
and the EndpointSlices are populated. So the problem is not on the
Services side.

### 3. Verify the Ingresses

```bash
kubectl -n cka-n04 get ingress
kubectl -n ingress-nginx logs deployment/ingress-nginx-controller --tail=20
```

`kubectl get ingress` returns nothing. The controller still responds, but
with its default backend: this is the expected behavior when no
`rules[].host` matches the request's `Host` header.

### 4. Understand the role of the Host header

Traffic arrives on `IP:NodePort`: there is no DNS resolution of
`apps.example.com` involved. It is the HTTP `Host` header that carries the
requested name. The controller reads this header, looks for an Ingress whose
`rules[].host` matches, then applies the path rule. Hence the `-H` option of
`curl`: it simulates a real client that would have resolved
`apps.example.com` to the controller's IP.

## Fix

Create the Ingress with a single host rule and two paths:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: apps
  namespace: cka-n04
spec:
  ingressClassName: nginx
  rules:
    - host: apps.example.com
      http:
        paths:
          - path: /a
            pathType: Prefix
            backend:
              service:
                name: app-a
                port:
                  number: 80
          - path: /b
            pathType: Prefix
            backend:
              service:
                name: app-b
                port:
                  number: 80
```

Apply:

```bash
kubectl apply -f ingress-apps.yaml
```

### Important details

- `metadata.name: apps` and `metadata.namespace: cka-n04`: the Ingress must be
  in the same namespace as the Services it references (backends are
  resolved in the Ingress namespace).
- `spec.rules[].host: apps.example.com`: exact match with the `Host` header
  (without the port). Any other host falls through to the default backend.
- `pathType: Prefix`: `/a` matches `/a`, `/a/`, `/a/foo`, etc. The
  controller forwards the original path to the backend; `http-echo` responds
  `app-a` regardless of the path.
- `backend.service.name` / `port.number: 80`: references the port **of the
  Service**, not the container port. The controller then resolves the Service
  to its EndpointSlices, which point to `5678`. That is why you must not put
  `5678` in the Ingress.
- `ingressClassName: nginx`: optional if the controller also watches
  Ingresses without a class, but it makes the target explicit and avoids any
  ambiguity if multiple controllers are installed.

No modification of the Services or Deployments is necessary: all the
routing happens at the controller level.

## Verification

```bash
kubectl -n cka-n04 describe ingress apps

node_ip=$(cat nodeip.txt)
node_port=$(cat nodeport.txt)

kubectl -n cka-n04 exec client -- \
  curl -fsS -H 'Host: apps.example.com' "http://${node_ip}:${node_port}/a"
kubectl -n cka-n04 exec client -- \
  curl -fsS -H 'Host: apps.example.com' "http://${node_ip}:${node_port}/b"
```

Expected: `app-a` for `/a` and `app-b` for `/b`. `describe ingress` must
show the `apps.example.com` rule, the two `Prefix` paths, and the
`app-a`/`app-b` Services with their EndpointSlices.

To verify the role of the header, compare with:

```bash
kubectl -n cka-n04 exec client -- \
  curl -sS -o /dev/null -w '%{http_code}\n' "http://${node_ip}:${node_port}/a"
```

Without `Host`, the controller returns `404`: the request matches no
rule.

## Why this is realistic

- Exposing multiple applications behind a single HTTP entry point, with
  routing by host name and by path, is the most common use case
  of an Ingress.
- The symptom "the controller responds but returns 404" is typical of a
  missing Ingress, a misspelled host, or a backend that does not match
  an existing Service.
- Confusing the Service port (80) with the container port (5678) is a
  common mistake: the Ingress only knows about Services and their
  EndpointSlices.
- In production, you would use a real DNS name and a LoadBalancer in front of
  the controller rather than a NodePort, but the internal routing mechanism
  remains identical.
