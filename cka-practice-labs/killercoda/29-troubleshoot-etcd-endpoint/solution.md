# Solution — Fix the kube-apiserver etcd endpoint

## Root cause / approach

`setup.sh` replaced the etcd client port `2379` with the peer port `2380` in `--etcd-servers`. etcd only listens for clients on `2379` (`2380` is the etcd cluster port), so the `kube-apiserver` static Pod keeps failing and the API becomes unavailable. The kubelet recreates the static Pod as soon as the manifest changes; no manual restart is required.

## Steps

```bash
# The API is down: edit the manifest directly on the control-plane node
sudo grep -n -- '--etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml
# broken state: https://127.0.0.1:2380

# Confirm etcd's real client endpoint
sudo grep -n 'listen-client-urls' /etc/kubernetes/manifests/etcd.yaml
# expected: https://127.0.0.1:2379

# Fix only the --etcd-servers line
sudo sed -i '/--etcd-servers=/ s/:2380/:2379/' \
  /etc/kubernetes/manifests/kube-apiserver.yaml
sudo grep -- '--etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml

# Wait for the kubelet to recreate the static Pod and the API to answer
for _ in $(seq 1 60); do kubectl get --raw=/readyz >/dev/null 2>&1 && break; sleep 2; done
kubectl get --raw=/readyz
kubectl get nodes
kubectl get pods -A
kubectl get pod -n kube-system -l component=kube-apiserver
```

## Verification

```bash
bash validate.sh
```

## Notes

- The validator requires `--etcd-servers` to contain `:2379` (and no `:2380`) and the `kube-apiserver` Pod to be `Running 1/1`.
- The original backup is `$HOME/.cka-labs/cka-exercise-29-kube-apiserver.yaml.bak`. `reset.sh` copies it back over the manifest; it works even when the API is down because it only copies a file.
- Do not use `kubeadm reset`: it would destroy the cluster configuration and data.
- If the IP is also wrong, align it with etcd's `listen-client-urls`.
