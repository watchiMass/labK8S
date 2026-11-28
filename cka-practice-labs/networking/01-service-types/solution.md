# Solution — Service Types

> Read this after attempting the exercise.

## Symptom

The scenario contains no Service. From the `client` Pod:

```bash
kubectl -n cka-n01 exec client -- curl -sS --max-time 5 \
  http://web-cluster.cka-n01.svc.cluster.local/
```

it fails with a DNS resolution error (`Could not resolve host`), and
`http://<node-ip>:30080/` is refused. From `dns-client`,
`nslookup web-headless.cka-n01.svc.cluster.local` returns `NXDOMAIN`. Yet both
`web` Pods are `Running` and `Ready`.

## Diagnosis

### 1. State of Services and Pods

```bash
kubectl -n cka-n01 get services
kubectl -n cka-n01 get pods --show-labels -o wide
```

`kubectl get services` returns no objects. Both `web` Pods do carry the
`app=web` label and each has a distinct Pod IP address.

### 2. Verify that resolution is indeed tied to the Service

```bash
kubectl -n cka-n01 exec client -- cat /etc/resolv.conf
kubectl -n cka-n01 exec dns-client -- nslookup kubernetes.default.svc.cluster.local
```

The Pod uses CoreDNS (`kube-dns.kube-system.svc.cluster.local`) and names
that already exist do resolve: the problem is not the cluster DNS, but the
absence of records corresponding to the Services to be created.

### 3. Understand what a Service publishes

A Service with a selector does not create Pods: it asks the endpoints
controller to fill an **EndpointSlice** with the addresses of the Pods that
match the selector. It is this slice that kube-proxy turns into forwarding
rules. Without a Service, there is no virtual IP, no rule, and no DNS name.

## Fix

Create the three Services with the same `app: web` selector. Each Service has
its own role.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web-cluster
  namespace: cka-n01
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: web-node
  namespace: cka-n01
spec:
  type: NodePort
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
      nodePort: 30080
---
apiVersion: v1
kind: Service
metadata:
  name: web-headless
  namespace: cka-n01
spec:
  type: ClusterIP
  clusterIP: None
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
```

Apply:

```bash
kubectl apply -f services.yaml
```

Or directly:

```bash
kubectl -n cka-n01 create service clusterip web-cluster --tcp=80:80 \
  --dry-run=client -o yaml | kubectl apply -f -
```

then adapt `web-node` and `web-headless` (the simplest remains the manifest
above).

### What each type does

- **ClusterIP** (`web-cluster`): kube-proxy assigns a stable virtual IP
  in the Services range. `web-cluster.cka-n01.svc.cluster.local` resolves
  to this single IP; traffic is distributed between the two Pods. It is the
  default type and the only one usable for traffic internal to the cluster.
- **NodePort** (`web-node`): takes on the ClusterIP behavior and additionally
  opens port `30080` on **every** node. The Service remains reachable through
  its cluster IP; the NodePort is for clients outside the cluster. The default
  range is `30000-32767` and the port must be free.
- **Headless** (`web-headless`): `clusterIP: None` removes the virtual IP and
  kube-proxy's load balancing. DNS returns one A record per ready Pod, not a
  Service IP. The client chooses the address itself, which is useful for
  databases, StatefulSets, or any protocol that needs to know the individual
  instances.

In all three cases, the endpoints controller watches the selector and updates
the EndpointSlices as soon as a Pod becomes ready or disappears. The
EndpointSlices carry the label `kubernetes.io/service-name=<name>`.

### DNS

CoreDNS creates the records from the Services:

- ClusterIP Service: `web-cluster.cka-n01.svc.cluster.local` → A = ClusterIP;
- headless Service: `web-headless.cka-n01.svc.cluster.local` → an A response
  containing **the IP addresses of the ready Pods**.

That is why `nslookup` on the headless Service must show both addresses of the
`web` Pods, and why `curl` on the ClusterIP Service must return the nginx page.

## Verification

```bash
kubectl -n cka-n01 get services
kubectl -n cka-n01 get endpointslices \
  -l 'kubernetes.io/service-name in (web-cluster,web-node,web-headless)'

kubectl -n cka-n01 exec client -- \
  curl -fsS -o /dev/null -w '%{http_code}\n' \
  http://web-cluster.cka-n01.svc.cluster.local/

node_ip=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
kubectl -n cka-n01 exec client -- \
  curl -fsS -o /dev/null -w '%{http_code}\n' "http://${node_ip}:30080/"

kubectl -n cka-n01 exec dns-client -- \
  nslookup web-headless.cka-n01.svc.cluster.local
```

Expected:

- three Services present, `web-headless` with `CLUSTER-IP: None`;
- each EndpointSlice contains both Pod addresses;
- `200` for both the ClusterIP and the NodePort;
- `nslookup` shows both Pod IP addresses.

## Why this is realistic

- Choosing between ClusterIP, NodePort, and headless is a common architectural
  decision: internal access, temporary exposure on a node, or direct
  instance discovery.
- A poorly chosen NodePort (already in use or out of range) is rejected by the
  API; a misunderstood headless Service (expecting a single IP) produces
  surprising behavior on the client side.
- EndpointSlices are the modern source of truth for routing; the older
  `Endpoints` objects are deprecated.
- Headless DNS is the foundation of peer discovery for databases and
  stateful applications.
