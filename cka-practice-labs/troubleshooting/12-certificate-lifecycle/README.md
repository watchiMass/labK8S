# Certificate lifecycle

**Level 2 · 10 minutes · 85 points · Environment: both**

This exercise runs on the kubeadm control-plane node, with passwordless `sudo`
available. The serving certificate of `kube-apiserver`
(`/etc/kubernetes/pki/apiserver.crt`) and the serving certificate of the etcd
server (`/etc/kubernetes/pki/etcd/server.crt`) expire in 48 hours. The cluster
is currently healthy and the API answers requests.

## Task

Renew both control-plane certificates and reload them.

Requirements:

1. `/etc/kubernetes/pki/apiserver.crt` and
   `/etc/kubernetes/pki/etcd/server.crt` must be valid for at least 300 days.
2. Both certificates must keep their original subject and Subject Alternative
   Names, and must remain signed by the existing CAs.
3. `/etc/kubernetes/pki/ca.crt` and `/etc/kubernetes/pki/etcd/ca.crt` must not
   be replaced (their fingerprints must stay unchanged).
4. The `kube-apiserver` and `etcd` static Pods in namespace `kube-system` must
   be Running and Ready.
5. The Kubernetes API must answer `kubectl get --raw=/readyz`.

Only the Kubernetes documentation may be used.

## Prerequisites

- A kubeadm control-plane node with stacked etcd.
- Passwordless `sudo` for the current user.
- `kubectl` and `openssl` installed.

## Workflow

```bash
bash setup.sh      # prepare the scenario
cat README.md      # solve the task here
bash validate.sh   # run until every check passes
bash reset.sh      # clean up (even if unsolved)
```
