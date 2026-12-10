# Solution — Worker runtime recovery

> Read this after attempting the exercise.

## Symptom

The node recorded in `node.txt` is `NotReady`. The Pods intended for it,
including `probe` in the `cka-a10` namespace, do not start.

```bash
NODE="$(cat node.txt)"
kubectl get node "$NODE"
```

The `STATUS` column is `NotReady`. All the other nodes are healthy: this
is a problem local to the worker, not a control plane outage.

## Diagnosis

### 1. Confirm the node state

```bash
kubectl describe node "$NODE" | sed -n '/Conditions/,/Addresses/p'
```

The `Ready` condition is `False` with the reason `KubeletNotReady`:

```text
Type             Status  Reason            Message
----             ------  ------            -------
Ready            False   KubeletNotReady   container runtime not ready: ...
```

### 2. Look at the services on the worker

```bash
ssh "$NODE"
sudo systemctl status kubelet containerd --no-pager
sudo journalctl -u kubelet -n 200 --no-pager
sudo journalctl -u containerd -n 200 --no-pager
```

We observe that `containerd` runs, but that the kubelet fails to reach its
runtime:

```text
failed to get container runtime: ... dial unix /var/run/containerd/containerd.sock.broken:
connect: no such file or directory
```

The kubelet is therefore looking for a CRI socket that does not exist.

### 3. Inspect both configurations

```bash
sudo grep -nE 'containerRuntimeEndpoint:|--container-runtime-endpoint=' \
  /var/lib/kubelet/config.yaml /var/lib/kubelet/instance-config.yaml \
  /var/lib/kubelet/kubeadm-flags.env 2>/dev/null
sudo grep -n 'SystemdCgroup' /etc/containerd/config.toml
```

Result after the fault was injected:

```text
containerRuntimeEndpoint: unix:///var/run/containerd/containerd.sock.broken
...
SystemdCgroup = false
```

Depending on the kubeadm version, kubelet's CRI endpoint may instead appear
as `--container-runtime-endpoint` in `kubeadm-flags.env` or as
`containerRuntimeEndpoint` in `instance-config.yaml`.

Two settings were broken during the attempted runtime update:

1. **Kubelet CRI endpoint**: the `.broken` suffix points to a socket
   that does not exist. The kubelet can no longer create or list containers.
2. **containerd cgroup driver**: `SystemdCgroup = false` makes containerd use
   `cgroupfs`, whereas the kubelet is configured for `systemd`.
   Both components must use the same driver; otherwise the cgroup management of
   the Pods becomes inconsistent and the node does not stay stable.

The real containerd socket is `/var/run/containerd/containerd.sock`
(possibly `/run/containerd/containerd.sock`, which is the same path via
the `/var/run` symbolic link).

## Fix

Two equivalent approaches are acceptable. In both cases, you must
fix **both** settings, then restart containerd **before** the kubelet.

### Option A — restore the backups provided by the setup

`setup.sh` placed the original files in the exercise directory,
on the control plane:

```bash
NODE="$(cat node.txt)"

ssh "$NODE" 'sudo tee /etc/containerd/config.toml >/dev/null' \
  < containerd-config.toml.orig
ssh "$NODE" 'sudo tee /var/lib/kubelet/config.yaml >/dev/null' \
  < kubelet-config.yaml.orig
if [[ -f instance-config.yaml.orig ]]; then
  ssh "$NODE" 'sudo tee /var/lib/kubelet/instance-config.yaml >/dev/null' \
    < instance-config.yaml.orig
fi
if [[ -f kubeadm-flags.env.orig ]]; then
  ssh "$NODE" 'sudo tee /var/lib/kubelet/kubeadm-flags.env >/dev/null' \
    < kubeadm-flags.env.orig
fi
```

### Option B — fix both files by hand

```bash
NODE="$(cat node.txt)"
ssh "$NODE"
```

Then, on the worker:

```bash
# 1. Restore the original containerd socket in the kubelet's config files
for file in /var/lib/kubelet/config.yaml /var/lib/kubelet/instance-config.yaml \
  /var/lib/kubelet/kubeadm-flags.env; do
  if sudo test -f "$file"; then
    sudo sed -i 's#containerd.sock.broken#containerd.sock#' "$file"
  fi
done

# 2. Put the systemd cgroup driver back on the containerd side
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
```

Check the result:

```bash
sudo grep -nE 'containerRuntimeEndpoint:|--container-runtime-endpoint=' \
  /var/lib/kubelet/config.yaml /var/lib/kubelet/instance-config.yaml \
  /var/lib/kubelet/kubeadm-flags.env 2>/dev/null
sudo grep -n 'SystemdCgroup' /etc/containerd/config.toml
```

### Restart in the right order

```bash
sudo systemctl restart containerd
sudo systemctl restart kubelet
```

Containerd must be operational before the kubelet reconnects to it.
There is no point in restarting both at the same time: the kubelet would retry
its connection to the socket while containerd restarts.

## Verification

```bash
NODE="$(cat node.txt)"

kubectl get node "$NODE"
ssh "$NODE" 'systemctl is-active containerd kubelet'
kubectl -n cka-a10 get pod probe -o wide
kubectl -n cka-a10 get pod probe -o jsonpath='{.spec.nodeName}'; echo
```

Expected:

- the node is `Ready` (`Ready=True`);
- `containerd` and `kubelet` return `active`;
- `probe` is `Running` and its `.spec.nodeName` equals the value of `node.txt`;
- `containerd` uses `SystemdCgroup = true` again and the kubelet points
  to the containerd socket without `.broken`.

If the `probe` Pod had stayed `Pending`, it is scheduled as soon as the node
becomes `Ready` again; no redeployment is needed.

## Why this is realistic

- **Runtime update**: containerd and the kubelet are two distinct components,
  with their own configuration files. A partial update can leave a wrong CRI
  socket or a different cgroup driver.
- **CRI endpoint**: `containerRuntimeEndpoint` (or `--container-runtime-endpoint`) is the address of the CRI socket
  used by the kubelet. A typo (`.broken`, wrong path,
  wrong socket) prevents all container management, and the node becomes
  `NotReady` even if containerd is active.
- **Cgroup driver**: containerd and the kubelet must use the same driver,
  in practice `systemd` on modern distributions. A mix of
  `systemd`/`cgroupfs` causes cgroup creation errors and unstable Pods,
  or even a `NotReady` node. This is exactly why
  the lab installation configures `SystemdCgroup = true`.
- **No reset/rejoin**: `kubeadm reset` would remove the node's configuration
  and its certificates, then require a `kubeadm join`. Here, only two
  configuration values are wrong; fixing the files and restarting
  the services is enough, without touching the node's membership in the cluster.
- **Restart order**: restarting containerd then kubelet prevents the
  kubelet from looping on a momentarily missing socket.
