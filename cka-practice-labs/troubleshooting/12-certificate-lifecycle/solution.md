# Solution — Certificate lifecycle

> Read this after attempting the exercise.

## Symptom

The certificates served by `kube-apiserver` and etcd are about to expire
in 48 hours. The cluster still works, but as soon as `notAfter` is
exceeded, TLS clients (kubelet, kubectl, controller-manager, etc.) will refuse
the connection and the cluster will become unusable.

## Diagnosis

### 1. Check the expiration dates

```bash
sudo kubeadm certs check-expiration
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -dates -subject
openssl x509 -in /etc/kubernetes/pki/etcd/server.crt -noout -dates -subject
```

`check-expiration` shows about `2d` for `apiserver` and `etcd-server`, whereas
the other control-plane certificates are valid for one year.

### 2. Check the SANs and the certificate authority

```bash
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -ext subjectAltName
openssl x509 -in /etc/kubernetes/pki/etcd/server.crt -noout -ext subjectAltName
openssl verify -CAfile /etc/kubernetes/pki/ca.crt /etc/kubernetes/pki/apiserver.crt
openssl verify -CAfile /etc/kubernetes/pki/etcd/ca.crt /etc/kubernetes/pki/etcd/server.crt
```

The SANs must remain identical after renewal: the node's DNS name, the name
`kubernetes`, `kubernetes.default.svc.cluster.local`, the service and node IPs,
etc. The CAs must not change.

### 3. Record the CA fingerprints

```bash
openssl x509 -in /etc/kubernetes/pki/ca.crt -noout -fingerprint -sha256
openssl x509 -in /etc/kubernetes/pki/etcd/ca.crt -noout -fingerprint -sha256
```

They are recorded by `setup.sh` in `ca.sha256` and must remain
identical.

## Fix

### Recommended method: kubeadm

kubeadm reuses the existing private key, re-reads the subject and SANs of the
current certificate, and signs with the existing CA:

```bash
sudo kubeadm certs renew apiserver
sudo kubeadm certs renew etcd-server
```

`kubeadm certs renew all` would also work, but renews all the leaf
certificates, which is broader than required.

### Manual method: openssl

We regenerate each certificate with the same CN, the same SANs and the same CA. The
preparation phase created certificates valid for 2 days; the objective here being
≥ 300 days, we sign for 365 days. Example for the apiserver:

```bash
CRT=/etc/kubernetes/pki/apiserver.crt
KEY=/etc/kubernetes/pki/apiserver.key
CA=/etc/kubernetes/pki/ca.crt
CAKEY=/etc/kubernetes/pki/ca.key

CN=$(sudo openssl x509 -in "$CRT" -noout -subject -nameopt multiline \
  | sed -n 's/^[[:space:]]*commonName[[:space:]]*=[[:space:]]*//p' | head -n1)
SANS=$(sudo openssl x509 -in "$CRT" -noout -ext subjectAltName \
  | sed -n '2,$p' | sed -E 's/IP[[:space:]]*Address:/IP:/g' | tr -d '[:space:]')

TMP=$(mktemp -d)
printf 'subjectAltName=%s\n' "$SANS" > "$TMP/ext"
sudo openssl req -new -batch -key "$KEY" -subj "/CN=$CN" -out "$TMP/cert.csr"
sudo openssl x509 -req -in "$TMP/cert.csr" \
  -CA "$CA" -CAkey "$CAKEY" -set_serial "0x$(openssl rand -hex 16)" \
  -days 365 -extfile "$TMP/ext" -out "$TMP/cert.crt"

# Preserve the owner and permissions
OWNER=$(sudo stat -c '%u:%g' "$CRT")
MODE=$(sudo stat -c '%a' "$CRT")
sudo cp "$TMP/cert.crt" "$CRT"
sudo chown "$OWNER" "$CRT"
sudo chmod "$MODE" "$CRT"
sudo rm -rf "$TMP"
```

The same recipe applies to the etcd certificate, with
`CA=/etc/kubernetes/pki/etcd/ca.crt`,
`CAKEY=/etc/kubernetes/pki/etcd/ca.key` and
`KEY=/etc/kubernetes/pki/etcd/server.key`.

### Reload the certificates

kube-apiserver and etcd read their certificates at startup. The static Pods must
therefore be recreated. The kubelet watches `/etc/kubernetes/manifests`:
moving the manifests out and back forces the containers to stop and then restart.

```bash
sudo mv /etc/kubernetes/manifests/etcd.yaml /etc/kubernetes/etcd.yaml.cka
sudo mv /etc/kubernetes/manifests/kube-apiserver.yaml /etc/kubernetes/kube-apiserver.yaml.cka
sleep 10
sudo mv /etc/kubernetes/etcd.yaml.cka /etc/kubernetes/manifests/etcd.yaml
sleep 5
sudo mv /etc/kubernetes/kube-apiserver.yaml.cka /etc/kubernetes/manifests/kube-apiserver.yaml
```

You can also delete the mirror Pods
(`kubectl -n kube-system delete pod kube-apiserver-<node> etcd-<node>`), but
moving the manifests is more reliable: the content actually changes and the
kubelet recreates the containers with the new certificates.

Then wait for the API to come back:

```bash
kubectl get --raw=/readyz
```

## Verification

```bash
sudo kubeadm certs check-expiration
openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/apiserver.crt && echo OK
openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/etcd/server.crt && echo OK
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -subject -ext subjectAltName
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl -n kube-system get pods -l component=etcd
kubectl get --raw=/readyz
```

`-checkend 25920000` (300 days) must succeed for both certificates, the SANs
must be unchanged, the static Pods must be `1/1 Running` and
`/readyz` must respond `ok`.

## Backup and rollback

`setup.sh` backs up the original certificates and keys in `pki/` and the
CA fingerprints in `ca.sha256`. In case of a problem, `reset.sh` restores these
files, restarts the static Pods and waits for the API. You can also restore
manually:

```bash
sudo cp pki/apiserver.crt /etc/kubernetes/pki/apiserver.crt
sudo cp pki/apiserver.key /etc/kubernetes/pki/apiserver.key
sudo cp pki/etcd/server.crt /etc/kubernetes/pki/etcd/server.crt
sudo cp pki/etcd/server.key /etc/kubernetes/pki/etcd/server.key
```

## Why this is realistic

- Expiration of control-plane certificates is a classic cause
  of unavailability of a kubeadm cluster: beyond `notAfter`, the kubelet and
  kubectl reject the server certificate, and the cluster becomes
  unusable while the containers are still running.
- Renewal must keep the same CA, otherwise all the components that
  trust `ca.crt` (kubelet, proxy, controller-manager, scheduler)
  would reject the new certificates; the new CA would then have to be redistributed
  everywhere.
- Certificates are only read at component startup: renewing the
  files without restarting kube-apiserver and etcd leaves the old TLS
  connections in place.
- `kubeadm certs renew all` is broader than necessary; renewing
  only `apiserver` and `etcd-server` limits the scope and the risk.
