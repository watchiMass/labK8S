# Exercise 11 — Troubleshoot Cluster Components

**Environment: kubeadm-VMs · ~20 minutes**

> Scenario A stops kubelet on a worker over SSH; reset restarts it. setup.sh records the worker.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- A cluster with at least one control-plane node and one worker.
- SSH and sudo on the worker nodes.

## Tasks

### Scenario A: Broken kubelet

1. SSH to a worker node.
2. Stop the kubelet service.
3. From the control plane, observe the node become `NotReady`.
4. SSH back to the worker and inspect the kubelet logs.
5. Restart kubelet and verify the node returns to `Ready`.

### Scenario B: CoreDNS

1. Create a Pod and try to resolve a Service name.
2. Inspect the CoreDNS Pods in `kube-system`.
3. Inspect the CoreDNS logs.
4. Check the CoreDNS ConfigMap for misconfigurations.
5. Check that the `kube-dns` Service has endpoints.
6. Fix any issues and verify DNS resolution works.

### Scenario C: kube-proxy

1. Check whether kube-proxy Pods are running on all nodes.
2. Inspect the kube-proxy logs.
3. Inspect the kube-proxy ConfigMap.
4. Check the iptables rules on a node.

### Scenario D: API server audit logs

1. Find where audit logs are stored on the control-plane node.
2. Check the audit policy in the kube-apiserver manifest.
3. Find failed authentication attempts in the audit log.
4. Find requests denied by RBAC.
5. Correlate the user identity with the request details.

## Verify

```bash
k get nodes
k run test-dns --image=busybox:1.36 --rm -it -- nslookup kubernetes
k get endpoints -n kube-system
```

## Cleanup

`reset.sh` restarts kubelet on the worker used in Scenario A:

```bash
bash reset.sh
```
