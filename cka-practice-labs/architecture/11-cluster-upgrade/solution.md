# Solution — Cluster upgrade

> Read this after attempting the exercise.

## Symptom

There is no incident: the cluster is healthy in v1.36.x. The objective is a
planned version upgrade to v1.37.0. The file `before.txt` contains the
starting version; it must not be confused with the expected final state.

```bash
cat before.txt          # for example v1.36.7
kubectl get nodes       # all Ready
kubeadm version -o short
```

## Diagnosis

Before starting, we check the state of the cluster and the packages:

```bash
kubectl get nodes -o wide
kubectl get pods -n kube-system
kubeadm version -o short
apt-cache policy kubeadm kubelet kubectl
```

Important points:

- the Kubernetes repository is at
  `/etc/apt/sources.list.d/kubernetes.list` and still points to `v1.36`;
- the packages `kubeadm`, `kubelet` and `kubectl` are **held**
  (`apt-mark hold`), which prevents `apt-get install` from updating them;
- the target version is provided by the official v1.37 repository of `pkgs.k8s.io`.

## Fix

The upgrade is **always control plane first**, then the
workers one by one. Kubernetes' version policy requires that the kubelet
not be newer than the API server, and `kubeadm` only handles a gap of one
minor version.

### 1. Control plane

Modify the repository then update the index:

```bash
sudo sed -i 's#v1\.36#v1.37#' /etc/apt/sources.list.d/kubernetes.list
cat /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update
```

Unhold the held packages, then install the target `kubeadm`:

```bash
sudo apt-mark unhold kubeadm
sudo apt-get install -y kubeadm=1.37.0-*
kubeadm version -o short
```

Check the upgrade plan and apply it:

```bash
sudo kubeadm upgrade plan
sudo kubeadm upgrade apply v1.37.0
```

Install the matching `kubelet` and `kubectl`, then restart the
kubelet:

```bash
sudo apt-mark unhold kubelet kubectl
sudo apt-get install -y kubelet=1.37.0-* kubectl=1.37.0-*
sudo systemctl daemon-reload
sudo systemctl restart kubelet
sudo apt-mark hold kubeadm kubelet kubectl
```

The final `hold` is not mandatory for the exercise, but it is good
practice: it prevents an unplanned update from breaking the cluster.

### 2. Workers

For **each** worker, from the control plane:

```bash
# list the workers, then choose one of them
kubectl get nodes -l '!node-role.kubernetes.io/control-plane'
NODE="<worker-name>"

kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data
```

Then, on the worker:

```bash
ssh "$NODE"

sudo sed -i 's#v1\.36#v1.37#' /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update

sudo apt-mark unhold kubeadm
sudo apt-get install -y kubeadm=1.37.0-*
sudo kubeadm upgrade node

sudo apt-mark unhold kubelet kubectl
sudo apt-get install -y kubelet=1.37.0-* kubectl=1.37.0-*
sudo systemctl daemon-reload
sudo systemctl restart kubelet
sudo apt-mark hold kubeadm kubelet kubectl
```

Finally, uncordon the worker from the control plane:

```bash
kubectl uncordon "$NODE"
```

Notes:

- `kubectl drain --ignore-daemonsets` is essential because Cilium and
  `kube-proxy` are DaemonSets: their Pods are ignored during
  eviction, and they restart automatically with the new kubelet.
- `--delete-emptydir-data` allows evicting Pods that use
  `emptyDir` volumes.
- `kubeadm upgrade node` on a worker does not do `apply`: it updates the
  local node configuration (kubelet, kube-proxy) for the new version.
- Do not forget `apt-mark unhold` before each installation: without it,
  `apt-get install kubelet=1.37.0-*` refuses to modify the held package.
- Do not run a global `apt-get upgrade` and do not reinstall Cilium: only
  the Kubernetes packages (`kubeadm`, `kubelet`, `kubectl`) are concerned.

## Verification

```bash
kubectl get nodes -o wide
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.nodeInfo.kubeletVersion}{"\n"}{end}'
kubeadm version -o short

kubectl -n kube-system get deployment coredns
kubectl -n kube-system get daemonset cilium
kubectl -n kube-system get daemonset kube-proxy
kubectl -n kube-system get pods
```

Expected:

- the three nodes are `Ready` and show `v1.37.0`;
- `kubeadm version -o short` returns `v1.37.0`;
- CoreDNS, Cilium and `kube-proxy` are fully `Ready`;
- no node is left cordoned (`kubectl get nodes` does not show
  `SchedulingDisabled`).

If a worker does not become `Ready` again, check
`sudo journalctl -u kubelet -n 200` on that worker: the kubelet may not have
been installed in the right version, or the restart failed.

## Why this is realistic

- **Control plane first order**: the API server must be in v1.37 before
  the kubelets are. A kubelet newer than the API server is not
  supported, whereas an older kubelet (up to three minor versions)
  is. `kubeadm upgrade apply` updates the control plane, then
  `kubeadm upgrade node` prepares each worker.
- **Held packages**: the lab uses `apt-mark hold` to avoid involuntary
  updates. A controlled upgrade therefore starts with
  `apt-mark unhold`, and ends with a new `hold`.
- **Drain/uncordon**: draining a worker avoids interrupting application Pods
  during the kubelet restart; `--ignore-daemonsets` is
  necessary to avoid blocking on the DaemonSets.
- **No downgrade in reset.sh**: once the packages and the nodes are in
  v1.37, going back to v1.36 would require reinstalling the packages and doing
  `kubeadm upgrade` in the other direction, which is not reliably
  supported. The Vagrant lab being disposable, the cleanest approach is to
  rebuild it.
