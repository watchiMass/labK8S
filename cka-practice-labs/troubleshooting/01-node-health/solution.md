# Solution — Worker node recovery

> Read this after attempting the exercise.

## Symptom

The worker registered in `node.txt` is no longer `Ready`. The node's `Ready`
condition is `False` (or `Unknown`) and the `probe` Pod in the `cka-t01`
namespace, even though it is pinned to this worker, remains `Pending`. The other
nodes and the control plane are working: the Kubernetes API responds normally.

## Diagnosis

### 1. Identify the affected node

```bash
NODE=$(cat node.txt)
kubectl get nodes -o wide
kubectl describe node "$NODE"
```

The output of `describe node` should be read first:

- `Conditions` section: `Ready False`, with for example
  `KubeletNotReady` or `NodeStatusUnknown`;
- `Taints` section: the node controller adds
  `node.kubernetes.io/not-ready:NoSchedule` as long as the node is not healthy,
  which prevents new Pods from being scheduled.

### 2. Inspect the kubelet service on the worker

```bash
ssh "$NODE" 'systemctl status kubelet --no-pager'
ssh "$NODE" 'systemctl is-active kubelet; systemctl is-enabled kubelet'
ssh "$NODE" 'sudo journalctl -u kubelet --no-pager -n 80'
```

We observe:

- `Active: inactive (dead)`: the kubelet service is stopped;
- `is-enabled` returns `disabled`: the service will not start on the next
  boot;
- the journal stops at the service shutdown, with no certificate,
  configuration or API connection error.

The cause is therefore a **stopped and disabled kubelet service**, not a node
identity problem (certificates, kubeconfig, CNI), nor a network problem.

### 3. Understand the chain of events

1. kubelet stopped: the node no longer publishes its status to the API.
2. After the node controller's grace period, the `Ready` condition switches to
   `False` and the taint `node.kubernetes.io/not-ready:NoSchedule` is added.
3. The scheduler no longer places the `probe` Pod on this node, and the Pod remains
   `Pending`.
4. `disabled` guarantees that the problem would reappear on every worker
   reboot, even after a manual `restart`.

## Fix

Simply re-enable and start the unit on the worker:

```bash
NODE=$(cat node.txt)
ssh "$NODE" 'sudo systemctl enable --now kubelet'
```

- `enable` creates the automatic startup link (persistent after reboot);
- `--now` starts the service immediately.

Immediate check:

```bash
ssh "$NODE" 'systemctl is-active kubelet; systemctl is-enabled kubelet'
```

The two commands must respectively return `active` and `enabled`.

### Why not run `kubeadm reset` then `kubeadm join`?

The node has retained its entire identity: certificates in
`/etc/kubernetes/pki`, `kubelet.conf`, CNI configuration and local state. A
`kubeadm reset` would delete these elements and require a new join, with
a risk of configuration loss and unnecessary interruption. The problem is
strictly a service lifecycle problem.

### Why is `enable` essential?

A simple `systemctl start kubelet` would make the node `Ready` again right now,
but the unit would remain `disabled`: it would not start after a worker
reboot. The task explicitly requires an `enabled` service at boot.

## Verification

```bash
NODE=$(cat node.txt)

# The node becomes Ready again (may take a few tens of seconds)
kubectl get node "$NODE" -w

# The pinned Pod is scheduled and then started on this worker
kubectl -n cka-t01 get pod probe -o wide

# Final check
bash validate.sh
```

Expected result:

- `kubelet`: `active` and `enabled`;
- node `Ready` condition: `True`;
- `probe` Pod: phase `Running`, `.spec.nodeName` equal to the node in `node.txt`.

The `node.kubernetes.io/not-ready` taint disappears automatically as soon as the
node becomes healthy again, which allows the scheduler to place the pending Pod.

## Why this is realistic

- During maintenance, an operator may stop the kubelet to inspect
  a node and forget to re-enable it; an accidental `disable` during an installation
  script is also common.
- The symptom is misleading: existing Pods may remain visible
  (frozen status) while the node no longer receives anything, and any new
  scheduling fails silently from the user's perspective.
- The distinction between `start` (immediate) and `enable` (persistent) is a classic
  exam and production point.
