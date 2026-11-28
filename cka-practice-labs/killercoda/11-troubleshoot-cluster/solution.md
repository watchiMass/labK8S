# Solution — Troubleshoot Cluster Components

## Root cause / approach

Each component has its own symptoms and diagnostic sources: the systemd journal for kubelet, logs and the ConfigMap for CoreDNS, the DaemonSet and iptables for kube-proxy, and the audit log for the API server.

## Steps

### Scenario A — kubelet stopped on a worker
```bash
WORKER=$(cat "$HOME/.cka-labs/cka-11-worker")   # recorded by setup.sh

ssh "$WORKER" 'sudo systemctl stop kubelet'
kubectl get nodes                                  # the worker goes NotReady
ssh "$WORKER" 'sudo journalctl -u kubelet -n 100 --no-pager'
ssh "$WORKER" 'sudo systemctl start kubelet'
kubectl get nodes                                  # back to Ready
```

### Scenario B — CoreDNS
```bash
kubectl run dns-test --image=busybox:1.36 --rm -it --restart=Never -- \
  nslookup kubernetes.default.svc.cluster.local
kubectl get pods -n kube-system -l k8s-app=kube-dns -o wide
kubectl logs -n kube-system -l k8s-app=kube-dns
kubectl get configmap coredns -n kube-system -o yaml
kubectl get endpoints kube-dns -n kube-system
kubectl -n kube-system rollout restart deployment/coredns   # after fixing the Corefile
```

### Scenario C — kube-proxy
```bash
kubectl get pods -n kube-system -l k8s-app=kube-proxy -o wide
kubectl logs -n kube-system -l k8s-app=kube-proxy
kubectl get configmap kube-proxy -n kube-system -o yaml
sudo iptables -t nat -L KUBE-SERVICES -n | head
```

### Scenario D — API server audit logs
```bash
sudo grep -nE 'audit-log-path|audit-policy-file' /etc/kubernetes/manifests/kube-apiserver.yaml
sudo tail -n 200 /var/log/kubernetes/audit/audit.log
sudo grep -E '"code":(401|403)' /var/log/kubernetes/audit/audit.log | tail
```

## Verification

```bash
kubectl get nodes
kubectl get pods -n kube-system
bash validate.sh
```

## Notes

- `setup.sh` records the worker in `~/.cka-labs/cka-11-worker`; `reset.sh` restarts kubelet there and deletes the `test-dns` Pod.
- The automated validator only checks cluster health: Ready nodes, CoreDNS, kube-proxy, `kube-dns` endpoints, and DNS resolution. Scenarios A-D remain inspection exercises.
- The actual audit path is the one in `--audit-log-path`; if the option is absent, audit logging is not enabled on this lab.
