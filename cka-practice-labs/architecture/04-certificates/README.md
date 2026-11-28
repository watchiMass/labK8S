# Control-plane certificate renewal

**Level 1 · 7 minutes · 50 points · Environment: both**

This cluster was created with `kubeadm`, so its control-plane certificates are
managed by kubeadm. Certificate rotation is part of routine maintenance: the
certificates must be renewed while the control plane is healthy, before any of
them expires.

## Task

1. Renew all kubeadm-managed control-plane certificates.
2. Restart the control-plane static Pods so that they load the renewed
   certificates.
3. Verify that the Kubernetes API is healthy again.
4. Write the output of `kubeadm certs check-expiration` to a file named
   `cert-expiration.txt` in this exercise directory. The file must contain the
   `apiserver` certificate entry.
5. The API server certificate at `/etc/kubernetes/pki/apiserver.crt` must be
   valid for at least 300 days (25920000 seconds).
6. The cluster certificate authority must not change: do not regenerate the
   cluster CA.
7. At the end, the `kube-apiserver` static Pod must be Ready and
   `kubectl get --raw=/readyz` must succeed.

## Prerequisites

- Run the commands on the kubeadm control-plane node.
- Root or passwordless `sudo`, plus the `kubeadm` and `openssl` binaries.
- The control-plane static Pods are running before you start.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved); certificate renewal is kept
```
