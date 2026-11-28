# Solution — etcd backup and restore

> Read this after attempting the exercise.

## Symptom

The ConfigMap `restore-marker` has been deleted from the namespace `cka-a06`. No
classic Kubernetes backup can recreate it: you must restore the
complete state of etcd from a snapshot. At the end, the ConfigMap must reappear
with `value=42`, and the control plane must stay healthy.

## Diagnosis

### 1. Locate etcd and its data directory

```bash
kubectl -n kube-system get pods -l component=etcd -o wide
sudo grep -nE -- '--data-dir|mountPath|path:' /etc/kubernetes/manifests/etcd.yaml
```

We find the static Pod `etcd-<control-plane>`, the argument
`--data-dir=/var/lib/etcd` and the `hostPath` `/var/lib/etcd` mounted into the
container. etcd is a **static Pod**: it is the kubelet that starts it
from the files in `/etc/kubernetes/manifests/`.

### 2. Check etcd health and client access

```bash
TOOLS="$(cd ../.. && pwd)/tools"
ETCDCTL="$(command -v etcdctl 2>/dev/null || find "$TOOLS" -maxdepth 2 -type f -name etcdctl | head -n1)"
ETCDUTL="$(command -v etcdutl 2>/dev/null || find "$TOOLS" -maxdepth 2 -type f -name etcdutl | head -n1)"

sudo "$ETCDCTL" --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  endpoint health
```

The exact path of the binaries is displayed by `setup.sh`. The certificates under
`/etc/kubernetes/pki/etcd/` are `0600 root`: the etcd commands must
therefore run with `sudo`.

### 3. Observe the absence of the ConfigMap

```bash
kubectl -n cka-a06 get configmap restore-marker
kubectl -n cka-a06 get configmaps
```

`NotFound` is expected: it is this state that the snapshot must undo.

## Fix

### 1. Take the snapshot

Always before deleting anything:

```bash
sudo "$ETCDCTL" --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  snapshot save "$(pwd)/etcd-backup.db"

sudo chown "$(id -un):$(id -gn)" etcd-backup.db
"$ETCDUTL" snapshot status etcd-backup.db
```

`snapshot status` shows in particular the hash, the revision and the number of keys.
The `chown` is not mandatory for the restore, but it lets you
re-read/validate the file without `sudo`.

### 2. Delete the ConfigMap

```bash
kubectl -n cka-a06 delete configmap restore-marker
kubectl -n cka-a06 get configmap restore-marker   # NotFound
```

This deletion is deliberately written into etcd: it is what the
restore must erase.

### 3. Stop the apiserver then etcd

We move the manifests out of the directory watched by the kubelet. The kubelet
then deletes the corresponding static Pods.

```bash
sudo mv /etc/kubernetes/manifests/kube-apiserver.yaml /tmp/
sudo mv /etc/kubernetes/manifests/etcd.yaml /tmp/
sleep 10
```

Why the apiserver first? As long as it runs, it can write to etcd.
During a restore, we want a frozen state, without concurrent writes:
otherwise the restored data and the recent writes mix and the
result is no longer consistent (risk of application "split-brain").

### 4. Restore the snapshot into a new directory

```bash
sudo "$ETCDUTL" snapshot restore "$(pwd)/etcd-backup.db" \
  --data-dir /var/lib/etcd-restore
```

`etcdutl snapshot restore` **must** write to a fresh directory. It refuses
to write over an existing data directory, because it rebuilds the
BoltDB files and the WAL from the snapshot. The original directory
`/var/lib/etcd` stays intact: it is our safety net.

### 5. Point the etcd manifest to the new directory

```bash
sudo sed -i 's#/var/lib/etcd#/var/lib/etcd-restore#g' /tmp/etcd.yaml
sudo grep -nE -- '--data-dir|mountPath|path:' /tmp/etcd.yaml
```

The substitution touches the three consistent places in the manifest:

```yaml
- --data-dir=/var/lib/etcd-restore
  volumeMounts:
  - mountPath: /var/lib/etcd-restore
    name: etcd-data
  volumes:
  - hostPath:
      path: /var/lib/etcd-restore
```

Modifying only `--data-dir` is not enough: the `hostPath` would continue to
mount the old directory into the container.

### 6. Restart etcd, then the apiserver

```bash
sudo mv /tmp/etcd.yaml /etc/kubernetes/manifests/etcd.yaml
sleep 15
sudo mv /tmp/kube-apiserver.yaml /etc/kubernetes/manifests/kube-apiserver.yaml
```

The kubelet recreates the Pods as soon as the manifests reappear. etcd must
be operational before the apiserver, otherwise the latter loops on a connection
error. You can follow the startup with:

```bash
kubectl -n kube-system get pods -l component=etcd -w
sudo journalctl -u kubelet -n 50 --no-pager
```

### 7. Wait for the API

```bash
kubectl get --raw=/readyz
```

While the apiserver is restarting, the command may fail for a few seconds.

## Verification

```bash
kubectl -n cka-a06 get configmap restore-marker -o jsonpath='{.data.value}'; echo
kubectl get namespace cka-a06
kubectl -n kube-system get pods -l component=etcd
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl get --raw=/readyz && echo
"$ETCDUTL" snapshot status etcd-backup.db
```

Expected:

- `42` for `data.value`;
- namespace and ConfigMap present;
- `etcd` and `kube-apiserver` Pods `Running` and `Ready`;
- `/readyz` returns `ok`;
- the snapshot is readable by `etcdutl`.

## Why this is realistic

- etcd is the single source of truth of the cluster. An accidental deletion
  of an object, a corruption or a lost disk is fixed by restoring a
  snapshot, not by `kubectl apply`.
- The etcd restore is **global**: it brings all objects back to the
  revision of the snapshot. That is why you do it on an isolated cluster
  or after stopping the controllers that write.
- The restore is always done to a **new** data directory,
  then you modify the `hostPath` and `--data-dir` of the static Pod. It is a classic
  exam trap: forgetting the `hostPath` gives an etcd that starts but
  rereads the old data.
- Stopping the apiserver before etcd avoids writes during the operation and
  prevents the apiserver from serving an inconsistent state after the switchover.
- The static manifests are the only way to drive the control plane components
  in a kubeadm cluster: moving them out of the directory is
  the equivalent of a `systemctl stop`, and putting them back is a `start`.
