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
```
The setup appends an unsupported directive to the Corefile. Remove it (or restore the saved Corefile with `SCENARIO=B bash reset.sh`) and wait for CoreDNS to become ready.

### Scenario C — kube-proxy
```bash
kubectl get pods -n kube-system -l k8s-app=kube-proxy -o wide
kubectl logs -n kube-system -l k8s-app=kube-proxy
kubectl get configmap kube-proxy -n kube-system -o yaml
sudo iptables -t nat -L KUBE-SERVICES -n | head
```
The setup sets the kube-proxy configuration `mode` to an invalid value. Correct it (or restore the saved configuration with `SCENARIO=C bash reset.sh`) and wait for the DaemonSet Pods to become ready.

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

- `setup.sh` records the worker for Scenario A. Set `SCENARIO=B` or `SCENARIO=C` to apply those faults individually; `reset.sh` restores the saved component configuration.
- Scenarios B and C disrupt cluster DNS and Service networking until reset. Do not apply them together or on a shared cluster.
- The automated validator only checks cluster health: Ready nodes, CoreDNS, kube-proxy, `kube-dns` endpoints, and DNS resolution. It is expected to fail while Scenario B or C is active.
- Scenario D is inspection-only and depends on audit logging already being enabled on the cluster.
- The actual audit path is the one in `--audit-log-path`; if the option is absent, audit logging is not enabled on this lab.
