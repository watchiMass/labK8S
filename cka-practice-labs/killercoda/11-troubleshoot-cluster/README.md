# Exercise 11 — Troubleshoot Cluster Components

**Environment: kubeadm-VMs · ~20 minutes per scenario**

> Set up and reset one scenario at a time. Scenarios B and C intentionally break a cluster component and have separate backups.

> Run this exercise on the control-plane node (`base`), from the desktop terminal.

## Lab Requirements

- A cluster with at least one control-plane node and one worker.
- SSH and sudo on the worker nodes.

## Tasks

### Scenario A: Broken kubelet

Prepare with `bash setup.sh` (or `SCENARIO=A bash setup.sh`). The setup records a worker; stop kubelet manually to start the fault:

1. SSH to a worker node.
2. Stop the kubelet service.
3. From the control plane, observe the node become `NotReady`.
4. SSH back to the worker and inspect the kubelet logs.
5. Restart kubelet and verify the node returns to `Ready`.

### Scenario B: CoreDNS

Apply the fault with `SCENARIO=B bash setup.sh`. It appends an invalid directive to the CoreDNS Corefile.

1. Create a Pod and try to resolve a Service name.
2. Inspect the CoreDNS Pods in `kube-system`.
3. Inspect the CoreDNS logs.
4. Check the CoreDNS ConfigMap for misconfigurations.
5. Check that the `kube-dns` Service has endpoints.
6. Fix any issues and verify DNS resolution works.

### Scenario C: kube-proxy

Apply the fault with `SCENARIO=C bash setup.sh`. It sets an invalid `mode` in the kube-proxy ConfigMap.

1. Check whether kube-proxy Pods are running on all nodes.
2. Inspect the kube-proxy logs.
3. Inspect the kube-proxy ConfigMap.
4. Check the iptables rules on a node.

### Scenario D: API server audit logs

This is an inspection-only scenario; setup does not change the kube-apiserver or enable audit logging.

1. Find where audit logs are stored on the control-plane node.
2. Check the audit policy in the kube-apiserver manifest.
3. Find failed authentication attempts in the audit log.
4. Find requests denied by RBAC.
5. Correlate the user identity with the request details.

## Verify

Run these checks after restoring Scenario B or C; they are expected to fail while those faults are active.

```bash
k get nodes
k run test-dns --image=busybox:1.36 --rm -it -- nslookup kubernetes
k get endpoints -n kube-system
```

## Cleanup

Use the matching scenario when resetting B or C; the saved original configuration is restored:

```bash
SCENARIO=A bash reset.sh  # restart the Scenario A worker
SCENARIO=B bash reset.sh  # restore the original CoreDNS Corefile
SCENARIO=C bash reset.sh  # restore the original kube-proxy configuration
```
