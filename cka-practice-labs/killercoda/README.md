# Killercoda exercises — integrated series

Forty-nine exercises imported from the public
[`watchiMass/CKA-KillerCoda`](https://github.com/watchiMass/CKA-KillerCoda)
collection and harmonised with the rest of this lab:

- `question.md` is now `README.md` (English task statement);
- `cleanup.sh` is now `reset.sh`;
- each exercise has an English `solution.md` (root cause and commands);
- the four original series (`A` 01–16, `B` 17–32, `C` 33–49) are kept as the
  numeric order below;
- scripts that wrote under `/root` now use `$HOME`/`$HOME/.cka-labs`;
- storage, ingress, metrics-server and Gateway API prerequisites are installed
  by `setup.sh` when missing;
- node-level scripts document that they must run on the control-plane node.

## Requirements

- The 3-node Vagrant kubeadm lab (or a Killercoda CKA environment for the
  `both` exercises).
- `kubectl` cluster-admin, `bash`, `python3`, `openssl`, `curl`, and `helm` for
  the Helm exercises.
- Internet access for images, ingress-nginx, metrics-server, Argo CD, the
  Gateway API CRDs and the cert-manager CRDs.
- A CNI that enforces NetworkPolicy (Cilium in this lab).

## Environment tags

- **`both`** — works on the 3-node lab and on a Killercoda kubeadm
  environment; no worker SSH or multi-node placement required.
- **`kubeadm-VMs`** — run it from the desktop terminal on the control-plane
  node (`base`); it needs `/etc/kubernetes`, `sudo`, SSH to workers, multiple
  nodes or node-level changes.

## Workflow

```bash
cd ~/cka-practice-labs/killercoda/<NN-exercise>
bash setup.sh        # prepare the scenario / install prerequisites
cat README.md        # solve the task from this directory
bash validate.sh     # checks exit non-zero until the task is solved
bash reset.sh        # clean up (even if unsolved)
```

Read `solution.md` only after attempting the task. Run one exercise at a time.

## Catalog

### Series A — 01 to 16

| # | Directory | Title | Env | Min |
|---|---|---|---|---|
| 01 | [`01-pod-basics/`](01-pod-basics/) | Exercise 01 — Pod Basics | both | 10 |
| 02 | [`02-multi-container-pod/`](02-multi-container-pod/) | Exercise 02 — Multi-Container Pod (Native Sidecar) | both | 12 |
| 03 | [`03-configmap-secret/`](03-configmap-secret/) | Exercise 03 — ConfigMap and Secret | both | 12 |
| 04 | [`04-rbac/`](04-rbac/) | Exercise 04 — RBAC | both | 12 |
| 05 | [`05-networkpolicy/`](05-networkpolicy/) | Exercise 05 — NetworkPolicy | both | 15 |
| 06 | [`06-deployment-rollout/`](06-deployment-rollout/) | Exercise 06 — Deployment Rolling Update and Rollback | both | 12 |
| 07 | [`07-statefulset/`](07-statefulset/) | Exercise 07 — StatefulSet Deployment | both | 18 |
| 08 | [`08-node-drain-cordon/`](08-node-drain-cordon/) | Exercise 08 — Node Drain and Cordon | kubeadm-VMs | 12 |
| 09 | [`09-kubeadm-upgrade/`](09-kubeadm-upgrade/) | Exercise 09 — kubeadm Cluster Upgrade | kubeadm-VMs | 30 |
| 10 | [`10-static-pod/`](10-static-pod/) | Exercise 10 — Static Pod | kubeadm-VMs | 10 |
| 11 | [`11-troubleshoot-cluster/`](11-troubleshoot-cluster/) | Exercise 11 — Troubleshoot Cluster Components | kubeadm-VMs | 20 |
| 12 | [`12-storage-pv-pvc/`](12-storage-pv-pvc/) | Exercise 12 — Storage: PV, PVC, and StorageClass | both | 12 |
| 13 | [`13-helm-install-upgrade/`](13-helm-install-upgrade/) | Exercise 13 — Helm Install, Upgrade, and Rollback | both | 15 |
| 14 | [`14-kustomize-overlays/`](14-kustomize-overlays/) | Exercise 14 — Kustomize: Base and Overlay | both | 15 |
| 15 | [`15-gateway-api/`](15-gateway-api/) | Exercise 15 — Gateway API: Gateway and HTTPRoute | both | 15 |
| 16 | [`16-hpa/`](16-hpa/) | Exercise 16 — Horizontal Pod Autoscaler | both | 15 |

### Series B — 17 to 32

| # | Directory | Title | Env | Min |
|---|---|---|---|---|
| 17 | [`17-kubectl-debug/`](17-kubectl-debug/) | Exercise 17 — kubectl debug: Pod and Node | kubeadm-VMs | 15 |
| 18 | [`18-cri-dockerd-setup/`](18-cri-dockerd-setup/) | Exercise 18 — CRI-dockerd Installation and Configuration | kubeadm-VMs | 25 |
| 19 | [`19-ingress-classic/`](19-ingress-classic/) | Exercise 19 — Classic Ingress | both | 15 |
| 20 | [`20-pod-security-standards/`](20-pod-security-standards/) | Exercise 20 — Pod Security Standards | both | 15 |
| 21 | [`21-jobs-cronjobs/`](21-jobs-cronjobs/) | Exercise 21 — Jobs and CronJobs | both | 12 |
| 22 | [`22-priorityclass/`](22-priorityclass/) | Exercise 22 — PriorityClass | both | 12 |
| 23 | [`23-resource-requests-tuning/`](23-resource-requests-tuning/) | Exercise 23 — Resource Requests Tuning | kubeadm-VMs | 12 |
| 24 | [`24-priorityclass-patch/`](24-priorityclass-patch/) | Exercise 24 — PriorityClass and Patch Operations | both | 12 |
| 25 | [`25-storage-waitforfirstconsumer/`](25-storage-waitforfirstconsumer/) | Exercise 25 — Storage with WaitForFirstConsumer Binding | both | 15 |
| 26 | [`26-cri-dockerd-setup/`](26-cri-dockerd-setup/) | Exercise 26 — CRI-dockerd Installation and Configuration | kubeadm-VMs | 25 |
| 27 | [`27-cni-tigera-install/`](27-cni-tigera-install/) | Exercise 27 — CNI Installation (Calico/Tigera Operator) | kubeadm-VMs | 30 |
| 28 | [`28-network-policy-complex/`](28-network-policy-complex/) | Exercise 28 — Complex NetworkPolicy | both | 20 |
| 29 | [`29-troubleshoot-etcd-endpoint/`](29-troubleshoot-etcd-endpoint/) | Exercise 29 — Troubleshoot a Broken Cluster (Incorrect etcd Endpoint) | kubeadm-VMs | 15 |
| 30 | [`30-tls-configuration-update/`](30-tls-configuration-update/) | Exercise 30 — TLS Configuration Update | both | 15 |
| 31 | [`31-argocd-gitops-setup/`](31-argocd-gitops-setup/) | Exercise 31 — Argo CD Setup and GitOps Deployment | both | 25 |
| 32 | [`32-service-endpoints-troubleshooting/`](32-service-endpoints-troubleshooting/) | Exercise 32 — Troubleshoot a Service with No Endpoints | both | 12 |

### Series C — 33 to 49 (CKA-PREP)

| # | Directory | Title | Env | Min |
|---|---|---|---|---|
| 33 | [`33-mariadb-persistent-volume/`](33-mariadb-persistent-volume/) | MariaDB Persistent Volume | both | 15 |
| 34 | [`34-argocd/`](34-argocd/) | Argo CD Helm Template | both | 12 |
| 35 | [`35-sidecar/`](35-sidecar/) | Sidecar | both | 12 |
| 36 | [`36-resource-allocation/`](36-resource-allocation/) | Resource Allocation | both | 12 |
| 37 | [`37-hpa/`](37-hpa/) | HPA | both | 15 |
| 38 | [`38-crds/`](38-crds/) | CRDs | both | 12 |
| 39 | [`39-priorityclass/`](39-priorityclass/) | PriorityClass | both | 12 |
| 40 | [`40-cni-network-policy/`](40-cni-network-policy/) | Install a CNI with NetworkPolicy Enforcement | both | 12 |
| 41 | [`41-cri-dockerd/`](41-cri-dockerd/) | CRI-Dockerd | kubeadm-VMs | 20 |
| 42 | [`42-taints-tolerations/`](42-taints-tolerations/) | Taints and Tolerations | kubeadm-VMs | 10 |
| 43 | [`43-gateway-api/`](43-gateway-api/) | Gateway API Migration | both | 15 |
| 44 | [`44-ingress/`](44-ingress/) | Ingress | both | 12 |
| 45 | [`45-network-policy/`](45-network-policy/) | Network Policy | both | 15 |
| 46 | [`46-storage-class/`](46-storage-class/) | StorageClass | both | 12 |
| 47 | [`47-etcd-fix/`](47-etcd-fix/) | etcd Endpoint Fix | kubeadm-VMs | 15 |
| 48 | [`48-nodeport/`](48-nodeport/) | NodePort | both | 10 |
| 49 | [`49-tls-config/`](49-tls-config/) | TLS Configuration | kubeadm-VMs | 15 |

## Special cases

- **09-kubeadm-upgrade** is irreversible; run it last or rebuild the lab
  afterwards. The lab is built on v1.36.7 and the exercise upgrades it.
- **10-static-pod, 11-troubleshoot-cluster, 29-troubleshoot-etcd-endpoint,
  47-etcd-fix** change node/control-plane state. Each `reset.sh` restores it;
  run them on a disposable lab only.
- **18/26/41 (cri-dockerd)** install packages and may reconfigure the kubelet
  runtime. Do not run them on a shared cluster.
- **27-cni-tigera-install** needs a cluster with no CNI. `setup.sh` refuses
  when Cilium or Calico is already present, so it cannot run on this Cilium
  lab without rebuilding the cluster without a CNI.
- **15-gateway-api and 43-gateway-api** install the CRDs and a mock
  GatewayClass; without a controller the routes are validated structurally.
  `networking/07-gateway-route` covers the same topic with the lab conventions.
- **17-kubectl-debug** automates the Pod-debug part; the node-debug part is an
  interactive check.
- **Shared add-ons:** ingress-nginx, metrics-server, the local-path
  provisioner, Argo CD CRDs, cert-manager CRDs and the Gateway API CRDs may
  stay installed after `reset.sh`. This is intentional: they are reused by
  later exercises.

## Checking the structure

```bash
bash validate-structure.sh
```

The script checks the 49 directories, the five required files, Bash syntax,
executable scripts, the absence of `/root/` paths and the old
`question.md`/`cleanup.sh` names.
