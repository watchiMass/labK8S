# Solution — Rejoining a worker node

> Read this after attempting the exercise.

## Symptom

`kubectl get nodes` no longer lists the worker recorded in `node.txt`. The
`node-agent` DaemonSet has no Pod on this node, and the `kubelet` service there
is stopped. The rest of the cluster (control plane and second worker) works
normally.

## Diagnosis

### 1. Identify the target node

```bash
cat node.txt
kubectl get nodes -o wide
kubectl -n cka-a05 get pods -l app=node-agent -o wide
```

The name read from `node.txt` does not appear in `kubectl get nodes`, and no
`node-agent` Pod has this `spec.nodeName`.

### 2. Check the local state of the worker

```bash
NODE=$(cat node.txt)
ssh "$NODE" 'systemctl is-active kubelet'
ssh "$NODE" 'ls -l /etc/kubernetes/kubelet.conf /etc/kubernetes/pki 2>&1'
ssh "$NODE" 'sudo journalctl -u kubelet -n 40 --no-pager'
```

After a `kubeadm reset`, the file `/etc/kubernetes/kubelet.conf`, the
node certificates and the CNI configuration are gone. The kubelet therefore
has no identity to register with: restarting it is not enough, you must
do another `kubeadm join`. On the API side, the Node object has also been
deleted.

### 3. Verify that no other node is affected

```bash
kubectl get nodes
kubectl get pods -A -o wide | grep -v Running
```

The control plane and the second worker must remain `Ready`: there is no
need to recreate the cluster.

## Fix

### 1. Generate a join command on the control plane

```bash
NODE=$(cat node.txt)
JOIN=$(sudo kubeadm token create --print-join-command)
echo "$JOIN"
```

The generated command looks like:

```text
kubeadm join <control-plane-endpoint> --token <token> --discovery-token-ca-cert-hash sha256:<hash>
```

`kubeadm token create` produces a **bootstrap token** (24h lifetime by
default) and `--print-join-command` adds the fingerprint of the cluster CA
certificate. This fingerprint prevents an attacker from impersonating the API
during the TLS bootstrap.

For a token that does not expire (lab only):

```bash
sudo kubeadm token create --ttl 0 --print-join-command
```

### 2. Run the join on the worker

```bash
ssh "$NODE" "sudo $JOIN"
```

The kubelet uses the token to send a certificate request (CSR) to the
control plane. kubeadm created the RoleBinding
`kubeadm:kubelet-bootstrap` that authorizes this group to submit CSRs, then
automatic approval turns the CSR into a client certificate signed by the
cluster CA. The kubelet then writes `/etc/kubernetes/kubelet.conf` and
registers as a Node.

If the join fails because the node believes it is already a member:

```bash
ssh "$NODE" 'sudo kubeadm reset -f'
ssh "$NODE" 'sudo rm -rf /etc/cni/net.d/*'
ssh "$NODE" "sudo $JOIN"
```

`kubeadm reset` removes the kubelet configuration, the node certificates,
the `/var/lib/kubelet` directory and the CNI files. This is exactly the state
in which the scenario left the worker.

### 3. Let the CNI reinstall the network configuration

The Cilium DaemonSet (already present in the cluster) schedules an agent on the
new node and rewrites `/etc/cni/net.d`. The node becomes `Ready` when the
kubelet can reach the API and the Pod network is initialized.

## Verification

```bash
NODE=$(cat node.txt)
kubectl get node "$NODE" -o wide
kubectl -n cka-a05 get pods -l app=node-agent -o wide
ssh "$NODE" systemctl is-active kubelet
```

Expected:

- the node is listed and shows `Ready`;
- a `node-agent` Pod is `Running` with `spec.nodeName` equal to the node;
- `systemctl is-active kubelet` returns `active`;
- the other two nodes are still `Ready`.

## Why this is realistic

- In production, a worker can be reinstalled, have suffered a disk failure or
  have been deliberately removed for maintenance. You put it back into the
  cluster with `kubeadm join`, without touching the control plane.
- A "reset" node no longer has either a client certificate or a kubelet
  configuration: starting the service is not enough, a new TLS join is
  required.
- Bootstrap tokens expire (24h by default). A join command kept in a runbook
  from the day before often fails; you must generate a new one.
- The CA hash is part of the trust mechanism: the kubelet refuses to
  talk to an endpoint whose CA does not match.
