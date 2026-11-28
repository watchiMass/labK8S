# Solution — Load balancer

> Read this after attempting the exercise.

## Symptom

MetalLB is present, but a `LoadBalancer` Service stays at
`EXTERNAL-IP: <pending>`: no address pool is configured and no L2
announcement is published. Yet the `web` Pods are `Running` and `Ready`.

## Diagnosis

### 1. Verify MetalLB

```bash
kubectl -n metallb-system get pods
kubectl -n metallb-system get deployment,daemonset
```

The `controller` and the `speaker` (one per node) must be `Running`. The
controller assigns addresses to `LoadBalancer` Services, and the speakers
announce them on the network.

### 2. Verify the addressing configuration

```bash
kubectl -n metallb-system get ipaddresspool
kubectl -n metallb-system get l2advertisement
kubectl -n metallb-system get ipaddresspool lab-pool -o yaml
```

No pool and no announcement exist: MetalLB has no address to
distribute.

### 3. Verify the Service

```bash
kubectl -n cka-n08 get service web
kubectl -n cka-n08 get service web-lb -o yaml
kubectl -n cka-n08 get endpointslices -l kubernetes.io/service-name=web
```

A `LoadBalancer` Service stays `pending` as long as its allocation fails.
Also check the controller logs:

```bash
kubectl -n metallb-system logs deployment/controller | tail -n 40
```

### 4. Verify the network

```bash
kubectl get nodes -o wide
curl -s http://192.168.56.200/ -o /dev/null -w '%{http_code}\n'
```

The pool must be on the same L2 network as the nodes (`192.168.56.0/24` in
the Vagrant lab), otherwise the speakers' ARP responses will not reach the
clients.

## Fix

### 1. Pool and L2 announcement

```yaml
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: lab-pool
  namespace: metallb-system
spec:
  addresses:
    - 192.168.56.200-192.168.56.210
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: lab-l2
  namespace: metallb-system
spec:
  ipAddressPools:
    - lab-pool
```

```bash
kubectl apply -f metallb-pool.yaml
kubectl -n metallb-system get ipaddresspool,l2advertisement
```

### 2. LoadBalancer Service

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web-lb
  namespace: cka-n08
spec:
  type: LoadBalancer
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
```

```bash
kubectl apply -f web-lb.yaml
```

Key points:

- The `speaker` elected for an address answers ARP requests (IPv4) for that
  address on its node. Traffic therefore arrives at a cluster node, then
  kube-proxy directs it to a `web` Pod.
- `L2Advertisement` must explicitly reference `lab-pool` in
  `spec.ipAddressPools`; without it, the address is allocated but never announced
  and the Service remains unreachable from outside.
- The Service selects `app=web` and targets container port 80, which publishes
  both Pods as endpoints.
- A `LoadBalancer` Service has no data plane of its own: it depends on an
  external controller (here MetalLB) for the address and on kube-proxy/CNI for
  forwarding.

## Verification

```bash
# The address must be in the pool
kubectl -n cka-n08 get service web-lb -o wide

# Two ready endpoints
kubectl -n cka-n08 get endpointslices -l kubernetes.io/service-name=web-lb

# The nginx page must respond from the control node
EXT_IP=$(kubectl -n cka-n08 get service web-lb \
  -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
curl -s -o /dev/null -w '%{http_code}\n' "http://$EXT_IP/"
```

Expected: `EXTERNAL-IP` between `192.168.56.200` and `192.168.56.210`, two
endpoints, and an HTTP `200` code.

If it fails, inspect the logs of the elected speaker:

```bash
kubectl -n metallb-system logs daemonset/speaker | tail -n 50
```

## Why this is realistic

- On a bare-metal cluster (kubeadm), there is no load balancer
  provided by the cloud: without MetalLB, every `LoadBalancer` Service stays
  `<pending>`. This is a frequent exam case.
- The pool / announcement separation is intentional: a pool defines the
  available addresses, the announcement defines how they are exposed (L2/ARP or BGP).
- An L2 range must be routable and free; a pool outside the nodes' network
  produces a Service with an address but unreachable — a classic pitfall.
