# Solution — Fix the kube-apiserver etcd client port

## Root cause / approach

The static manifest `/etc/kubernetes/manifests/kube-apiserver.yaml` points to
the etcd peer port `2380` instead of the client port `2379`. The API server
therefore cannot reach etcd and the cluster is unavailable. The kubelet
watches this directory and automatically restarts the static Pod after the
fix.

## Steps

```bash
# Run on the control-plane node (base), with sudo

# 1. Check the backup created by setup.sh
ls -l "$HOME/.cka-labs/kube-apiserver.yaml.bak"

# 2. Replace the peer port 2380 with the client port 2379
sudo sed -i 's/:2380/:2379/g' \
  /etc/kubernetes/manifests/kube-apiserver.yaml

# 3. Check the --etcd-servers argument
sudo grep -- '--etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml

# 4. Wait for the static Pod to restart
sudo crictl ps | grep kube-apiserver
kubectl get nodes
```

## Verification

```bash
bash validate.sh
```

## Notes

- `sed` replaces every `:2380` occurrence; that is intended here, the manifest
  must no longer contain the peer port.
- Wait a few seconds and run `kubectl get nodes` again: the API server
  restarts automatically; there is no systemd service to restart.
- `reset.sh` restores the backup `$HOME/.cka-labs/kube-apiserver.yaml.bak`; do
  not delete that file before the lab is finished.
