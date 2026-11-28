# Solution — Rebuild the cluster from scratch

> Read this after attempting the exercise.

## Symptom

Every `kubectl` command fails:

```text
The connection to the server 192.168.56.10:6443 was refused - did you specify the right host or port?
```

The cluster no longer exists:

- `/etc/kubernetes/admin.conf` has disappeared (or is no longer valid);
- the kubelet is stopped on all three nodes;
- `/etc/cni/net.d` has been emptied;
- the nodes are no longer registered.

The files `kubeadm-config.yaml` and `workers.txt` have been left in the
exercise directory to rebuild the cluster.

## Diagnosis

### 1. Check the local state of the control plane

```bash
sudo ls -la /etc/kubernetes
sudo systemctl status kubelet --no-pager
sudo crictl ps -a
```

`/etc/kubernetes` is empty or incomplete, the kubelet is `inactive`, and no
`kube-apiserver` or `etcd` container runs anymore. The containerd runtime,
however, is still active: this is normal, the statement forbids
deleting it.

### 2. Read the provided configuration

```bash
cat kubeadm-config.yaml
cat workers.txt
```

```yaml
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
kubernetesVersion: v1.36.7
controlPlaneEndpoint: 192.168.56.10:6443
networking:
  podSubnet: 10.244.0.0/16
  serviceSubnet: 10.96.0.0/12
apiServer:
  certSANs:
    - 192.168.56.10
    - <control plane name>
    - 127.0.0.1
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: 192.168.56.10
  bindPort: 6443
nodeRegistration:
  criSocket: unix:///var/run/containerd/containerd.sock
```

`workers.txt` contains the two worker names, one per line.

### 3. Check the prerequisites

```bash
command -v kubeadm cilium kubectl
while read -r node; do ssh "$node" true; done < workers.txt
```

Old Cilium containers or iptables rules may remain; they do not
prevent a clean `kubeadm init` on a node whose `/var/lib/etcd` and
`/etc/cni/net.d` have been cleaned.

## Fix

### 1. Initialize the control plane

From the control plane, in the exercise directory:

```bash
sudo kubeadm init --config kubeadm-config.yaml
```

`kubeadm` generates a new certificate authority, new
API server certificates (with the SANs from the configuration), a new
`admin.conf`, and starts the static Pods `kube-apiserver`, `etcd`,
`kube-controller-manager` and `kube-scheduler`.

### 2. Install the admin kubeconfig

```bash
mkdir -p "$HOME/.kube"
sudo cp /etc/kubernetes/admin.conf "$HOME/.kube/config"
sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"
chmod 600 "$HOME/.kube/config"

kubectl get nodes
```

The old `$HOME/.kube/config` no longer works: it contains a client
certificate signed by the old CA, rejected by the new API. Copying the new
`admin.conf` is therefore mandatory, not just a convenience.

### 3. Install Cilium

```bash
cilium install --set ipam.mode=kubernetes
```

Next, you must let the Cilium DaemonSets start on the `NotReady` nodes
(CNI bootstrap phase):

```bash
for ds in cilium cilium-envoy; do
  if kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1; then
    kubectl -n kube-system patch daemonset "$ds" --type=merge \
      -p '{"spec":{"template":{"spec":{"tolerations":[{"operator":"Exists"}]}}}}'
  fi
done

kubectl -n kube-system rollout status daemonset/cilium --timeout=10m
```

The toleration `{"operator":"Exists"}` with no key or effect tolerates **all**
taints. This is essential: a node without a CNI stays `NotReady` and carries
in particular the taint `node.kubernetes.io/not-ready:NoExecute`. If the Cilium
agent does not tolerate this taint, it is never scheduled, the node never receives a
CNI and never becomes `Ready`: a circular block.

### 4. Join the workers

```bash
JOIN_COMMAND="$(sudo kubeadm token create --print-join-command)"
echo "$JOIN_COMMAND"

for node in $(cat workers.txt); do
  ssh "$node" "sudo $JOIN_COMMAND"
done
```

The generated command contains a fresh bootstrap token and
`--discovery-token-ca-cert-hash sha256:...`. The hash lets the worker
verify that it is indeed talking to the new cluster's CA before trusting
the token. Without this hash (or with an old token), the join fails.

Follow the arrival of the nodes:

```bash
kubectl get nodes -w
```

Wait until the three nodes are `Ready`. Cilium then takes care of creating
the Pods on the workers; CoreDNS and `kube-proxy` become `Ready` in turn.

### 5. Create the test workload

```bash
kubectl create namespace cka-a12
```

Then the `smoke` Deployment (YAML, the most readable version):

```bash
cat <<'YAML' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: smoke
  namespace: cka-a12
spec:
  replicas: 1
  selector:
    matchLabels:
      app: smoke
  template:
    metadata:
      labels:
        app: smoke
    spec:
      containers:
        - name: smoke
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML
```

Or imperatively:

```bash
kubectl -n cka-a12 create deployment smoke \
  --image=busybox:1.36 --replicas=1 -- sh -c 'sleep 3600'
```

## Verification

```bash
kubectl get nodes -o wide
kubectl -n kube-system get pods
kubectl -n kube-system get deployment coredns
kubectl -n kube-system get daemonset cilium kube-proxy

kubectl -n cka-a12 get deployment,pods
kubectl -n cka-a12 exec deployment/smoke -- \
  nslookup kubernetes.default.svc.cluster.local
```

Expected:

- exactly 3 nodes, all `Ready`;
- CoreDNS, Cilium and `kube-proxy` fully `Ready`;
- the `smoke` Deployment is `1/1`;
- `nslookup` returns the name `kubernetes.default.svc.cluster.local` and
  the address of the `kubernetes` Service (usually `10.96.0.1`).

## Why this is realistic

- **New CA, new `admin.conf`**: `kubeadm init` recreates a CA and
  certificates. The old kubeconfig contains a client certificate signed by
  the old CA; the API rejects it. You must therefore replace
  `$HOME/.kube/config`, even if the address `192.168.56.10:6443` has not changed.
- **Control plane endpoint and SAN**: `controlPlaneEndpoint` and
  `advertiseAddress` set the address used by the workers and by
  `kubectl`. The `certSANs` must cover this IP, the control plane hostname
  and `127.0.0.1`; otherwise the clients fail on TLS
  (`x509: certificate is valid for ...`).
- **Pod subnet**: `podSubnet: 10.244.0.0/16` feeds the
  kube-controller-manager, which allocates a CIDR per node. With
  `ipam.mode=kubernetes`, Cilium reads this CIDR on each node. Changing the
  subnet without changing Cilium would break the allocation of Pod addresses.
- **CNI bootstrap tolerations**: as long as no CNI is configured, the
  nodes are `NotReady`. Cilium must tolerate the `not-ready` and
  `unreachable` taints to be able to start despite this state, otherwise the cluster can
  never get out of the chicken-and-egg situation. An `Exists` toleration with no key is the
  simplest way to cover all bootstrap taints.
- **etcd data**: `kubeadm reset` does not guarantee a clean `/var/lib/etcd`.
  For a truly "from scratch" rebuild, you must delete this
  directory before `kubeadm init`, otherwise the old state can reappear.
- **CNI then join order**: Cilium is installed as soon as the control plane
  responds, before the workers join. Thus, when a worker joins, the Cilium
  agent is already ready to deploy on it and the node becomes `Ready` quickly.
- **Idempotent reset**: if the cluster is already healthy with 3 `Ready` nodes,
  `reset.sh` simply deletes the `cka-a12` namespace. Otherwise it
  resets the control plane, reinstalls Cilium and joins the missing workers
  with a fresh token.
