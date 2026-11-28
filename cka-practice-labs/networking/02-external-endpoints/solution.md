# Solution — External Endpoints

> Read this after attempting the exercise.

## Symptom

The `external-api` Service does not exist in `cka-n02`. From the `client` Pod:

```bash
kubectl -n cka-n02 exec client -- curl -sS --max-time 5 \
  http://external-api.cka-n02.svc.cluster.local/
```

it fails on name resolution. The `mock-external` workload, however, responds
when reached directly through its Pod IP (the one noted in `target-ip.txt`).

## Diagnosis

### 1. State of the namespaces

```bash
kubectl -n cka-n02 get services,endpointslices
kubectl -n cka-n02-ext get pods -o wide
cat target-ip.txt
```

`cka-n02` contains no Service: neither ClusterIP nor EndpointSlice. The
`mock-external` Pod is `Running` and its IP matches the one in the file.

### 2. Why a classic Service cannot select it

```bash
kubectl -n cka-n02-ext get pods --show-labels
```

A Service selector only looks for Pods **in its own namespace**. Here the
target workload is in `cka-n02-ext`. Even with an identical label, a Service
in `cka-n02` would not see it. And if the workload were an external server (a
VM, a managed database), it would have no Kubernetes labels at all anyway.

### 3. Verify that no controller will overwrite the configuration

An EndpointSlice is created automatically by the controller only for a
Service **with** a selector. A Service without a selector leaves the controller
inactive: the slices we write manually remain the source of truth. This is the
official method for attaching a non-Kubernetes target.

## Fix

### 1. Service without a selector

```yaml
apiVersion: v1
kind: Service
metadata:
  name: external-api
  namespace: cka-n02
spec:
  type: ClusterIP
  ports:
    - name: http
      port: 80
      targetPort: 80
```

No `selector` is declared. Kubernetes still assigns a ClusterIP and
a DNS name; all that remains is to fill in the endpoints manually.

### 2. Manual EndpointSlice

Replace the IP with the one from `target-ip.txt`:

```yaml
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: external-api-manual
  namespace: cka-n02
  labels:
    kubernetes.io/service-name: external-api
addressType: IPv4
ports:
  - name: http
    protocol: TCP
    port: 80
endpoints:
  - addresses:
      - 10.244.1.23
    conditions:
      ready: true
```

Apply:

```bash
target_ip=$(cat target-ip.txt)
sed "s/10.244.1.23/${target_ip}/" external-api.yaml | kubectl apply -f -
```

Or edit the YAML before applying it. The important fields:

- `metadata.labels.kubernetes.io/service-name: external-api`: it is this label,
  not the object name, that attaches the slice to the Service. It must
  match the Service name exactly.
- `addressType: IPv4`: the target is a literal IPv4 address. The other
  possible values are `IPv6` and `FQDN` (for an external name).
- `endpoints[].addresses`: list of IP addresses (or names for `FQDN`).
- `endpoints[].conditions.ready: true`: indicates that the target is ready and
  should be used by kube-proxy.
- `ports[]`: the port on which to reach the target. The `name` must match
  the Service port name (`http` here) so that the two are associated.

### 3. Check the result

```bash
kubectl -n cka-n02 get service external-api -o yaml
kubectl -n cka-n02 get endpointslices \
  -l kubernetes.io/service-name=external-api -o yaml
```

The Service must have a `spec.clusterIP` but no `spec.selector`. The slice
must show the target IP and a ready port 80.

## Verification

```bash
kubectl -n cka-n02 get endpointslices \
  -l kubernetes.io/service-name=external-api

kubectl -n cka-n02 exec client -- \
  curl -fsS -o /dev/null -w '%{http_code}\n' \
  http://external-api.cka-n02.svc.cluster.local/
```

Expected: HTTP `200` and the nginx welcome page. kube-proxy has programmed a
rule to the EndpointSlice address; traffic to the ClusterIP is
redirected to the external IP on port 80.

## Why this is realistic

- This is the standard way to expose a managed database, a legacy VM,
  a service from another cluster, or a server being migrated
  under a stable Kubernetes DNS name.
- The selector-less Service also lets you keep the same name and the same
  ClusterIP during a migration: you progressively switch the addresses of the
  EndpointSlice (for example to a new cluster) without changing the application
  code.
- The older `Endpoints` objects already allowed this, but they are
  deprecated in favor of EndpointSlices, which handle multi-address,
  multi-port, and IPv6 better.
- Watch out: the external IP can change. If the target is a Pod,
  the EndpointSlice will have to be updated on every restart; for a stable
  server, prefer `addressType: FQDN` with a DNS name.
