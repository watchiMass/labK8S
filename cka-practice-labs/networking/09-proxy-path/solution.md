# Solution — Proxy path

> Read this after attempting the exercise.

## Symptom

There is no outage: the `web` Service responds correctly, but
`kube-proxy` uses the **iptables** proxier. The goal is to switch to
the **IPVS** proxier without interrupting access to the existing Service.

```bash
kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.mode}{"\n"}'
```

It prints `iptables` (or nothing, which falls back to the default iptables
mode).

## Diagnosis

### 1. Current state of kube-proxy

```bash
kubectl -n kube-system get configmap kube-proxy -o yaml
kubectl -n kube-system get daemonset kube-proxy
kubectl -n kube-system get pods -l k8s-app=kube-proxy -o wide
kubectl get nodes -o wide
```

The ConfigMap contains `mode`; the DaemonSet must have one Pod per node, all
`Ready`.

### 2. Available kernel modules

```bash
lsmod | grep -E '^ip_vs'
lsmod | grep nf_conntrack
```

The IPVS proxier needs `ip_vs` and the schedulers (`ip_vs_rr`,
`ip_vs_wrr`, `ip_vs_sh`), as well as `nf_conntrack`. On a node where these
modules are not loaded, kube-proxy in IPVS mode fails to start or
stays stuck in `CrashLoopBackOff`.

## Fix

### 1. Load the modules on each node (before the restart)

On each node — locally on the control plane, via `ssh` on the workers:

```bash
sudo modprobe ip_vs
sudo modprobe ip_vs_rr
sudo modprobe ip_vs_wrr
sudo modprobe ip_vs_sh
sudo modprobe nf_conntrack
```

Make the loading persistent across reboots:

```bash
cat <<'EOF' | sudo tee /etc/modules-load.d/kube-proxy-ipvs.conf
ip_vs
ip_vs_rr
ip_vs_wrr
ip_vs_sh
nf_conntrack
EOF
```

Immediate check:

```bash
lsmod | grep -E '^ip_vs'
```

### 2. Switch the ConfigMap to ipvs mode

```bash
kubectl -n kube-system edit configmap kube-proxy
```

Modify the `mode` key in `data`:

```yaml
data:
  config.conf: |-
    # ...
  mode: "ipvs"
```

Or, without an editor:

```bash
kubectl -n kube-system patch configmap kube-proxy --type merge \
  -p '{"data":{"mode":"ipvs"}}'
```

### 3. Restart the DaemonSet

The ConfigMap is mounted into the `kube-proxy` Pods: the Pods must be recreated
so that the new mode is read.

```bash
kubectl -n kube-system rollout restart daemonset/kube-proxy
kubectl -n kube-system rollout status daemonset/kube-proxy --timeout=180s
```

### 4. Record the result

```bash
printf 'ipvs\n' > mode.txt
```

## Verification

```bash
# Effective mode
kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.mode}{"\n"}'

# All kube-proxy Pods Ready
kubectl -n kube-system get daemonset kube-proxy
kubectl -n kube-system get pods -l k8s-app=kube-proxy -o wide

# The logs must mention the IPVS proxier
kubectl -n kube-system logs daemonset/kube-proxy | grep -i 'ipvs'

# The Service remains reachable
kubectl -n cka-n09 exec client -- \
  wget -q -O - -T 5 http://web.cka-n09.svc.cluster.local/
```

With `ipvsadm` installed on a node, you can also see the IPVS Services:

```bash
sudo ipvsadm -Ln
```

kube-proxy creates a dummy interface `kube-ipvs0` carrying the
ClusterIP addresses, and `ipvsadm` lists the destinations to the Pods.

## Why this is realistic

- **iptables** evaluates a linear rule chain per connection; the cost
  grows with the number of Services and endpoints. **IPVS** uses hash
  tables and a kernel scheduler, which scales better.
- IPVS is implemented in the kernel: without `ip_vs` and the schedulers
  (`rr`, `wrr`, `sh`), kube-proxy cannot work in this mode. Loading
  the modules **before** the restart avoids a data plane outage.
- The mode is read by kube-proxy at startup from the ConfigMap; a simple
  `rollout restart` recreates the Pods and applies the configuration.
- Verifying the Service from a Pod proves that the switch did not break
  existing resolution and forwarding.
