# CKA Practice Labs — Targeted Series

Hands-on labs focused on the three heaviest domains of the **Certified
Kubernetes Administrator (CKA)** exam, aligned with the official
[CKA v1.37 curriculum](https://github.com/cncf/curriculum/blob/main/CKA_Curriculum_v1.37.pdf):

| CKA domain | Weight | Series |
|---|---|---|
| Troubleshooting | 30% | [`troubleshooting/`](troubleshooting/) (12 exercises) |
| Cluster Architecture, Installation & Configuration | 25% | [`architecture/`](architecture/) (12 exercises) |
| Services & Networking | 20% | [`networking/`](networking/) (12 exercises) |
| Mixed | — | [`mini-exams/`](mini-exams/) (2 timed exams) |
| Additional practice | — | [`killercoda/`](killercoda/) (49 imported exercises) |

Each exercise is a self-contained directory with a task statement, a fault or
scenario injector, a behaviour-based validator and an idempotent reset. Task
statements are in English, like the real exam; **solutions and explanations are
in English too** (`solution.md`).

The full test log and the fixes made during validation are in
[VALIDATION.md](VALIDATION.md).

## Contents

- [Requirements](#requirements)
- [Environment tags](#environment-tags)
- [How to use an exercise](#how-to-use-an-exercise)
- [Troubleshooting series](#troubleshooting-series)
- [Architecture series](#architecture-series)
- [Networking series](#networking-series)
- [Mini-exams](#mini-exams)
- [Killercoda series](#killercoda-series)
- [Notes and limitations](#notes-and-limitations)

## Requirements

| Requirement | Notes |
|---|---|
| Kubernetes 1.36/1.37 kubeadm cluster | The Vagrant lab in the parent repository provides 1 control plane + 2 workers. A Killercoda CKA/kubeadm environment works for the `both` exercises. |
| Cluster-admin `kubectl` | The scripts use `kubectl` from `PATH`; node-level exercises also use `sudo` and `ssh` to workers. |
| CNI enforcing NetworkPolicy | Cilium or Calico. Flannel does not enforce NetworkPolicy, so the policy exercises cannot pass with it. |
| `helm` | Helm exercises (`architecture/07-helm-release`, `mini-exams/me02-network-and-delivery`). |
| `openssl`, `curl`, `timeout` | Certificate, HTTP and timeout checks. |
| etcd client tools | The etcd exercise downloads `etcdctl`/`etcdutl` into `tools/` if they are missing. |
| Internet access | Images, ingress-nginx, MetalLB, Gateway API CRDs, local-path provisioner, Helm charts and the optional v1.37 packages. |
| 2+ workers, SSH control-plane → workers | Only for `kubeadm-VMs` exercises: node health, drain, join, runtime config, upgrade, rebuild, MetalLB, CNI recovery, ME01. |

## Environment tags

- **`both`** — runs on the 3-node Vagrant kubeadm lab **and** on a
  Killercoda CKA/kubeadm environment. No worker SSH or multi-node placement is
  required.
- **`kubeadm-VMs`** — requires the Vagrant lab: 2 workers, SSH from the
  control plane to workers, multi-node placement, or node-level package
  operations.

Some exercises install shared components on first run (`ingress-nginx`,
`MetalLB`, Gateway API CRDs, `local-path-provisioner`). These are left installed
by `reset.sh`; subsequent runs reuse them.

## How to use an exercise

```bash
cd cka-practice-labs/<series>/<NN-exercise>
bash setup.sh        # create the scenario / inject the fault(s)
cat README.md        # solve the task from this directory
bash validate.sh     # prints ✔ PASSED / ✘ FAILED and X/Y checks; exit 0 only when solved
bash reset.sh        # restore the environment (even if unsolved)
```

Rules that apply to every exercise:

- Run **one exercise at a time** and `reset.sh` before moving to the next.
- `setup.sh` is safe to re-run; `reset.sh` is idempotent.
- Node-level exercises must run on the kubeadm control-plane node; `setup.sh`
  writes a neutral `node.txt` when a specific worker is involved.
- `validate.sh` tests behaviour (DNS, HTTP, endpoints, scheduling, RBAC), not
  the exact YAML the candidate wrote. It prints one green `✔ PASSED` or red
  `✘ FAILED` line per requirement, shows the expected/actual value on failure,
  then a `X/Y checks passed` summary; it exits `0` only when every check passes.
  Colors are disabled when stdout is not a terminal or `NO_COLOR` is set.
- Every validator uses the shared helpers in [`lib/common.sh`](lib/common.sh):
  `check "label" command...` for predicates, and `check_eq` / `check_contains`
  for value and substring comparisons.
- Read `solution.md` only after attempting the task.

Mini-exams use the same workflow but `validate.sh` prints a weighted score; you
need **100/100**. They are intended to be run in 60 minutes without consulting
the solutions.

## Troubleshooting series

| # | Directory | Title | Level | Min | Pts | Environment |
|---|---|---|---|---|---|---|
| T01 | [`01-node-health`](troubleshooting/01-node-health/) | Worker node recovery | 1 | 7 | 50 | kubeadm-VMs |
| T02 | [`02-scheduling-failure`](troubleshooting/02-scheduling-failure/) | Batch workload placement | 1 | 6 | 50 | both |
| T03 | [`03-app-restarts`](troubleshooting/03-app-restarts/) | Orders API restart loop | 1 | 7 | 50 | both |
| T04 | [`04-image-rollout`](troubleshooting/04-image-rollout/) | Catalog rollout blocked | 1 | 6 | 50 | both |
| T05 | [`05-service-reachability`](troubleshooting/05-service-reachability/) | Service reachability | 2 | 10 | 85 | both |
| T06 | [`06-scheduling-stall`](troubleshooting/06-scheduling-stall/) | Scheduling stall | 2 | 10 | 85 | both |
| T07 | [`07-control-plane-outage`](troubleshooting/07-control-plane-outage/) | Control-plane outage | 3 | 15 | 120 | both |
| T08 | [`08-name-resolution`](troubleshooting/08-name-resolution/) | Name resolution | 2 | 10 | 85 | both |
| T09 | [`09-access-denied`](troubleshooting/09-access-denied/) | Access denied | 2 | 10 | 85 | both |
| T10 | [`10-traffic-isolation`](troubleshooting/10-traffic-isolation/) | Traffic isolation | 3 | 15 | 120 | both |
| T11 | [`11-volume-binding`](troubleshooting/11-volume-binding/) | Volume binding | 3 | 15 | 120 | both |
| T12 | [`12-certificate-lifecycle`](troubleshooting/12-certificate-lifecycle/) | Certificate lifecycle | 2 | 10 | 85 | both |

Covered skills: kubelet/systemd, taints and scheduling, pod logs and rollout
diagnosis, image pulls, Service selectors/targetPorts/EndpointSlices,
kube-scheduler and apiserver static Pods, CoreDNS, RBAC, NetworkPolicy, PV/PVC
binding and certificate renewal.

## Architecture series

| # | Directory | Title | Level | Min | Pts | Environment |
|---|---|---|---|---|---|---|
| A01 | [`01-rbac-scoped`](architecture/01-rbac-scoped/) | Scoped RBAC for a developer | 1 | 6 | 50 | both |
| A02 | [`02-serviceaccount-access`](architecture/02-serviceaccount-access/) | Cluster-wide node access for a ServiceAccount | 1 | 7 | 50 | both |
| A03 | [`03-node-maintenance`](architecture/03-node-maintenance/) | Worker node maintenance | 1 | 7 | 50 | kubeadm-VMs |
| A04 | [`04-certificates`](architecture/04-certificates/) | Control-plane certificate renewal | 1 | 7 | 50 | both |
| A05 | [`05-node-join`](architecture/05-node-join/) | Rejoin a worker node | 2 | 12 | 85 | kubeadm-VMs |
| A06 | [`06-etcd-backup-restore`](architecture/06-etcd-backup-restore/) | etcd snapshot and restore | 2 | 12 | 85 | both |
| A07 | [`07-helm-release`](architecture/07-helm-release/) | Helm release lifecycle | 2 | 10 | 85 | both |
| A08 | [`08-kustomize-overlay`](architecture/08-kustomize-overlay/) | Kustomize production overlay | 2 | 10 | 85 | both |
| A09 | [`09-crd-operator`](architecture/09-crd-operator/) | Custom resource and operator | 2 | 12 | 85 | both |
| A10 | [`10-runtime-config`](architecture/10-runtime-config/) | Worker runtime recovery | 3 | 15 | 120 | kubeadm-VMs |
| A11 | [`11-cluster-upgrade`](architecture/11-cluster-upgrade/) | Cluster upgrade | 3 | 18 | 120 | kubeadm-VMs |
| A12 | [`12-rebuild-cluster`](architecture/12-rebuild-cluster/) | Rebuild the cluster from scratch | 3 | 25 | 120 | kubeadm-VMs |

Covered skills: RBAC (Role/ClusterRole/bindings/ServiceAccounts), drain and
cordon, kubeadm certificates, join/reset, etcd snapshot/restore, Helm,
Kustomize, CRDs/operators, containerd/CRI and kubelet configuration, cluster
upgrade, and a full kubeadm + Cilium rebuild. HA concepts are discussed in the
upgrade and rebuild solutions; the lab has a single control plane.

## Networking series

| # | Directory | Title | Level | Min | Pts | Environment |
|---|---|---|---|---|---|---|
| N01 | [`01-service-types`](networking/01-service-types/) | Service types | 1 | 7 | 50 | both |
| N02 | [`02-external-endpoints`](networking/02-external-endpoints/) | External endpoints | 1 | 6 | 50 | both |
| N03 | [`03-dns-customization`](networking/03-dns-customization/) | Cluster DNS customization | 1 | 7 | 50 | both |
| N04 | [`04-ingress-routing`](networking/04-ingress-routing/) | Ingress routing | 1 | 8 | 50 | both |
| N05 | [`05-ingress-policy`](networking/05-ingress-policy/) | Ingress policy | 2 | 10 | 85 | both |
| N06 | [`06-egress-policy`](networking/06-egress-policy/) | Egress policy | 2 | 10 | 85 | both |
| N07 | [`07-gateway-route`](networking/07-gateway-route/) | Gateway route | 2 | 12 | 85 | both |
| N08 | [`08-loadbalancer`](networking/08-loadbalancer/) | Load balancer | 2 | 12 | 85 | kubeadm-VMs |
| N09 | [`09-proxy-path`](networking/09-proxy-path/) | Proxy path | 2 | 10 | 85 | both |
| N10 | [`10-policy-matrix`](networking/10-policy-matrix/) | Policy matrix | 3 | 15 | 120 | both |
| N11 | [`11-tls-and-isolation`](networking/11-tls-and-isolation/) | TLS and isolation | 3 | 15 | 120 | both |
| N12 | [`12-cni-recovery`](networking/12-cni-recovery/) | CNI recovery | 3 | 15 | 120 | kubeadm-VMs |

Covered skills: ClusterIP/NodePort/LoadBalancer/headless, EndpointSlices,
CoreDNS, ingress-nginx, NetworkPolicy ingress/egress with selectors and
`ipBlock`, Gateway API, MetalLB, kube-proxy modes, a multi-namespace policy
matrix, TLS termination with isolation, and Cilium recovery.

## Mini-exams

| # | Directory | Title | Level | Min | Pts | Environment |
|---|---|---|---|---|---|---|
| ME01 | [`me01-recovery-under-pressure`](mini-exams/me01-recovery-under-pressure/) | Recovery under pressure | 4 | 60 | 100 | kubeadm-VMs |
| ME02 | [`me02-network-and-delivery`](mini-exams/me02-network-and-delivery/) | Network and delivery | 4 | 60 | 100 | both |

ME01 combines a node fault, a broken scheduler, a Service without endpoints, an
RBAC error and a storage binding problem. ME02 combines Ingress, NetworkPolicy,
Gateway API, Helm and RBAC. The validators print a weighted score; the target is
100/100 within the time limit.

## Killercoda series

[`killercoda/`](killercoda/) contains 49 exercises imported from the public
[`watchiMass/CKA-KillerCoda`](https://github.com/watchiMass/CKA-KillerCoda)
collection (series A/B/C, originally 01–49), harmonised to the same five-file
layout. The full catalog, environment tags and safety notes are in
[`killercoda/README.md`](killercoda/README.md).

These exercises are complementary: they cover single-scenario drills (Pods,
PSS, Jobs, PriorityClass, TLS, Argo CD, cri-dockerd) that the targeted series
does not repeat. Some are destructive or require a CNI-less cluster; check the
environment tag and the note in each `README.md` before running `setup.sh`.

## Notes and limitations

- **Cluster version:** the Vagrant lab is built on Kubernetes v1.36.7 (see the
  parent `Vagrantfile`, `CKA_K8S_VERSION`). `architecture/11-cluster-upgrade`
  upgrades it to **v1.37.0** and `reset.sh` deliberately does **not**
  downgrade. Run A11 last, or rebuild the lab afterwards; A12 expects v1.36.7.
- **Destructive exercises:** A11 upgrades packages and kubelets; A12 destroys
  and rebuilds the cluster; A05 resets a worker; node-level exercises stop
  kubelet/containerd or edit static Pod manifests. Use a disposable lab only.
- **NetworkPolicy on Killercoda:** the CKA/kubeadm Killercoda environment uses
  Cilium and supports the policy exercises. On a CNI without NetworkPolicy
  enforcement (for example Flannel), the policy validators will fail by design.
- **External egress:** N06 uses `1.1.1.1:80` and `1.0.0.1:80` to demonstrate an
  external `ipBlock`. Pods need outbound Internet access. Cilium does not apply
  `ipBlock` to Pod IPs/host entities, which is why the exercise uses public
  addresses.
- **Gateway API:** `networking/07-gateway-route` installs the CRDs but no
  Gateway controller, so the HTTPRoute is validated structurally. The solution
  explains what a controller would do with the same object.
- **Shared installers:** ingress-nginx, MetalLB, Gateway API CRDs and the
  local-path provisioner are installed once and left in place by `reset.sh`.
  Running many exercises on a small lab can leave several add-ons running.
- **Images:** the labs use `nginx:1.27-alpine`, `busybox:1.36`,
  `curlimages/curl:8.10.1`, `hashicorp/http-echo:1.0` and
  `alpine/k8s:1.36.2`. The first run of each exercise may spend a minute or two
  pulling images.
- **Solutions:** each `solution.md` is in English and includes the root cause,
  the correction and the verification commands.
