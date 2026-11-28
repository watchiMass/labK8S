# Solution — Renewing the control plane certificates

> Read this after attempting the exercise.

## Symptom

The cluster still works, but the control plane certificates are approaching
their expiration date. If nothing is done, `kube-apiserver`,
`kube-controller-manager`, `kube-scheduler`, etcd and the kubeadm clients
will stop working at the same deadline (one year after
installation by default). The API will then return errors of the type
`x509: certificate has expired or is not yet valid`, and the cluster will become
unusable.

## Diagnosis

List the status of the certificates managed by kubeadm:

```bash
sudo kubeadm certs check-expiration
```

The output contains one line per certificate (`apiserver`,
`apiserver-kubelet-client`, `front-proxy-client`, `etcd-server`,
`etcd-peer`, `etcd-healthcheck-client`, as well as the client certificates of
the kubeconfigs). The `RESIDUAL TIME` column indicates the remaining time.

Complete this with OpenSSL and the component status:

```bash
sudo openssl x509 -enddate -noout -in /etc/kubernetes/pki/apiserver.crt
sudo openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/apiserver.crt \
  && echo "valid for at least 300 days"
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl get --raw=/readyz
```

## Fix

### 1. Renew all the kubeadm certificates

```bash
sudo kubeadm certs renew all
```

`renew all` renews:

- the control plane server and client certificates
  (`apiserver`, `apiserver-kubelet-client`, `front-proxy-client`);
- the etcd certificates (`etcd-server`, `etcd-peer`,
  `etcd-healthcheck-client`);
- the client certificates embedded in the kubeconfigs
  `/etc/kubernetes/admin.conf`, `controller-manager.conf`, `scheduler.conf`
  and `kubelet.conf`.

The renewal is local and idempotent. It **does not touch** the certificate
authorities (`ca.crt` / `ca.key` and `front-proxy-ca.crt` / `.key`): the
cluster CA stays the same, so no node needs to receive a
new CA.

### 2. Restart the static control plane Pods

The components loaded their old certificates into memory at startup:
you must restart their containers so that they read the new files.

Robust method, valid everywhere: temporarily remove each static
manifest and then put it back. The kubelet stops the Pod when the manifest
disappears, then recreates it when it reappears.

```bash
restart_static_pod() {
  local component="$1"
  local manifest="/etc/kubernetes/manifests/${component}.yaml"
  sudo mv "$manifest" "/tmp/${component}.yaml"
  sleep 15
  sudo mv "/tmp/${component}.yaml" "$manifest"
  sleep 15
}

sudo cp -a /etc/kubernetes/manifests /tmp/manifests-backup
restart_static_pod etcd
restart_static_pod kube-apiserver
restart_static_pod kube-controller-manager
restart_static_pod kube-scheduler
```

During the restart of `kube-apiserver`, `kubectl` is momentarily
unavailable: this is normal. Wait a few tens of seconds before
retesting.

Alternative if `crictl` is available: stop the component's container;
the kubelet restarts it automatically (`Always` policy):

```bash
sudo crictl ps --name kube-apiserver
sudo crictl stop <container-id>
```

Do not settle for deleting the mirror Pod (`kubectl delete pod
kube-apiserver-<node>`): the kubelet recreates the mirror without necessarily
restarting the process, which would then keep the old certificate in memory.

If `kubelet.conf` has been renewed, also restart the kubelet:

```bash
sudo systemctl restart kubelet
```

### 3. Write the expiration report

From the exercise directory:

```bash
sudo kubeadm certs check-expiration > cert-expiration.txt
```

The file must contain the line for the `apiserver` certificate with an
expiration date after the renewal.

## Verification

```bash
sudo kubeadm certs check-expiration
sudo openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/apiserver.crt \
  && echo "OK: more than 300 days"
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl get --raw=/readyz
```

Expected results: the certificates show about one year of remaining
validity, the `kube-apiserver` Pod is `Running` and `Ready`, `/readyz` returns
`ok`, and `cert-expiration.txt` contains the `apiserver` entry.

## Note on reset.sh

`reset.sh` only deletes `cert-expiration.txt` and `before.txt`. The
renewal is **not** reverted: it is idempotent, has no side effect and
keeps the same CA. Re-running `setup.sh` on an already renewed cluster is
therefore harmless.

## Why this is realistic

- kubeadm certificate expiration is one of the most classic causes of incidents
  on a cluster that has not been updated for a year:
  the API stops responding all at once.
- `kubeadm certs renew` is the official procedure; it keeps the CA and
  does not require resetting the cluster or rejoining the nodes.
- Renewing the files is not enough: each component must be
  restarted to reload its certificate. This is the step most often
  forgotten.
- Understanding that the CA does not change is essential: otherwise you wrongly
  believe that you need to redistribute certificates to the workers, which is not
  the case here.
