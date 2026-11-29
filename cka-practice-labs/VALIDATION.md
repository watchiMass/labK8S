# Validation report

Date: 2026-11-28
Test cluster: 3-node Vagrant lab (`base` + `node01` + `node02`), Kubernetes
v1.36.7 at the start, upgraded to v1.37.0 by the A11 exercise, Cilium 1.20.3,
containerd 2.2.1.

## Method

For every targeted unit:

1. `bash setup.sh` on the control-plane node (or from the host for API-only
   exercises);
2. `bash validate.sh` → must **fail**;
3. apply `solution.md`;
4. `bash validate.sh` → must **pass**;
5. `bash reset.sh` → verify a clean state and idempotence;
6. for destructive exercises (A05, A10–A12, N12, ME01), additionally verify
   that the cluster recovers after `reset.sh`.

Validations are behavioural: HTTP/DNS connectivity, endpoints, Pod placement,
logs, `kubectl auth can-i`, node versions, and so on.

## Targeted series — result

**38 of 38 units validated**: 36 exercises + 2 mini-exams.
Every `validate.sh` fails before the solution and passes after it; every tested
`reset.sh` restores a clean environment.

| Series | Units | Validation |
|---|---|---|
| Troubleshooting | T01–T12 | 12/12 PASS |
| Architecture | A01–A12 | 12/12 PASS |
| Networking | N01–N12 | 12/12 PASS |
| Mini-exams | ME01, ME02 | 2/2 PASS (100/100 each) |

### Detail

| Unit | Result | What was tested |
|---|---|---|
| T01 Worker node recovery | PASS | kubelet active/enabled, node Ready, probe scheduled |
| T02 Batch workload placement | PASS | taint kept, Pod on the reserved node |
| T03 Orders API restart loop | PASS | ConfigMap intact, Pod stable, logs |
| T04 Catalog rollout blocked | PASS | approved image, 2/2 Ready, no ImagePullBackOff |
| T05 Service reachability | PASS | ClusterIP unchanged, 2 endpoints, HTTP 200 |
| T06 Scheduling stall | PASS | scheduler Ready, Deployment scheduled |
| T07 Control-plane outage | PASS | API, etcd and data intact |
| T08 Name resolution | PASS | CoreDNS Ready, Service and kubernetes.default resolve |
| T09 Access denied | PASS | RBAC fixed, least privilege, REPORT_OK |
| T10 Traffic isolation | PASS | client/admin allowed, blocked denied, default deny |
| T11 Volume binding | PASS | PVC Bound, Pod on the right node, /data/ready |
| T12 Certificate lifecycle | PASS | 2 certificates > 300 days, CA unchanged, API healthy |
| A01 Scoped RBAC | PASS | get/list Pods, no Secrets/other namespaces |
| A02 ServiceAccount access | PASS | ClusterRole nodes, real token, no Secrets |
| A03 Worker node maintenance | PASS | cordon/drain, 4/4 Ready, node empty |
| A04 Control-plane certificate renewal | PASS | renewal, cert-expiration.txt, API |
| A05 Rejoin a worker node | PASS | node rejoined, kubelet active, DaemonSet |
| A06 etcd snapshot and restore | PASS | valid snapshot, ConfigMap restored, etcd/API |
| A07 Helm release lifecycle | PASS | install/upgrade/rollback, revision 3, 2/2 |
| A08 Kustomize production overlay | PASS | prod-web 3/3, image/labels, base intact |
| A09 Custom resource and operator | PASS | CRD Established, operator Ready, reconciliation |
| A10 Worker runtime recovery | PASS | containerd/kubelet, CRI, node Ready, probe |
| A11 Cluster upgrade | PASS | 3 nodes + kubeadm v1.37.0, components Ready |
| A12 Rebuild the cluster from scratch | PASS | init, Cilium, join, 3 nodes, DNS, smoke |
| N01 Service types | PASS | ClusterIP/NodePort/headless, DNS, endpoints |
| N02 External endpoints | PASS | selectorless Service, manual EndpointSlice |
| N03 Cluster DNS customization | PASS | CoreDNS rewrite, resolution, existing DNS |
| N04 Ingress routing | PASS | /a and /b through ingress-nginx |
| N05 Ingress policy | PASS | frontend/monitor allowed, other/intruder denied |
| N06 Egress policy | PASS | DNS, api by selector, 1.1.1.1 via ipBlock, 1.0.0.1 denied |
| N07 Gateway route | PASS | Gateway/HTTPRoute, hostnames, weights |
| N08 Load balancer | PASS | pool/L2, EXTERNAL-IP, HTTP 200 |
| N09 Proxy path | PASS | kube-proxy IPVS, 3/3, Service reachable |
| N10 Policy matrix | PASS | full matrix + DNS, default deny kept |
| N11 TLS and isolation | PASS | TLS Secret, HTTPS, direct access blocked |
| N12 CNI recovery | PASS | Cilium 3/3, probe Ready, DNS and cross-node ping |
| ME01 Recovery under pressure | PASS | 100/100 (node, scheduler, service, RBAC, storage) |
| ME02 Network and delivery | PASS | 100/100 (Ingress, NetworkPolicy, Gateway, Helm, RBAC) |

## Killercoda series — integration check

The 49 exercises imported from `watchiMass/CKA-KillerCoda` were harmonised to
the same layout (`README.md`, `setup.sh`, `validate.sh`, `reset.sh`,
`solution.md`) and adapted to run in the Vagrant cluster:

- `/root` state files and outputs now use `$HOME` or `$HOME/.cka-labs`;
- setup scripts install missing shared prerequisites (local-path, ingress-nginx,
  metrics-server, Gateway API CRDs, Argo CD and cert-manager CRDs);
- the Gateway exercises create a mock GatewayClass and validate the routes
  structurally, like `networking/07-gateway-route`;
- the node-level exercises document the control-plane requirement and record
  the selected worker for `reset.sh`;
- the single-node restriction of the MariaDB exercise was removed (hostPath
  caveat documented).

Checks performed:

- `validate-structure.sh`: 49 directories, five required files, Bash syntax,
  executable scripts, no `/root/` paths, no legacy `question.md`/`cleanup.sh`.
- Live smoke tests on the cluster for: 01, 05, 07, 10, 11, 15, 16, 17, 19, 20,
  28, 30, 32, 42, 44 and 48 — `setup.sh` succeeds, `validate.sh` fails before
  the solution, and `reset.sh` leaves no lab namespace behind.
- Solutions executed end to end for 01, 10, 15, 32 and 42: the validator passes
  after the documented steps and `reset.sh` restores the environment.
- Exercises 18, 26, 27, 29, 41 and 47 were reviewed statically only: they
  install runtimes/CNIs or edit control-plane manifests, and running them all
  would repeatedly break the shared lab. Their scripts and solutions document
  the destructive scope and the reset behaviour.
- The 49 solutions were produced from the validators and reviewed for the
  exact resource names, labels, ports and values; the full set was not executed
  end to end.

## Problems found and fixed during validation

1. **`kubectl` durations** — `kubectl rollout status --timeout=240` fails
   immediately (missing unit). Added a `duration` helper in `lib/common.sh`.
2. **T02** — without `nodeSelector`, the scheduler placed the Pod on the
   untainted node. The Deployment is now pinned to the reserved node.
3. **T03** — a container without a readiness probe is briefly `Ready` on every
   restart. The validator now waits for 6 seconds of stability.
4. **T01 / A10** — the `probe` Pod stayed Pending right after the node became
   Ready. Added a bounded wait for scheduling.
5. **T06 / T08 / T12** — `local timeout="$1" end=$((...timeout...))` with
   `set -u`: unbound variable. Split the assignments.
6. **T09** — `bitnami/kubectl:1.36` is no longer on Docker Hub. Replaced with
   `alpine/k8s:1.36.2` (kubectl + shell).
7. **T12** — 2-day certificates generated without an EKU made
   `kubeadm certs renew` fail (`must specify at least one ExtKeyUsage`). Added
   `extendedKeyUsage=serverAuth` and removed a race on apiserver readiness.
8. **A03** — `topologySpreadConstraints` counted the tainted control-plane
   domain, blocking the 4th Pod. Added `nodeTaintsPolicy: Honor`.
9. **A12** — `kubeadm init` failed when containerd was not active; the worker
   join raced the CRI socket; `cilium install` fails when the release exists.
   Added `systemctl enable --now containerd`, a wait for the CRI socket, join
   retries and a `cilium upgrade` fallback.
10. **N06** — Cilium does not enforce `ipBlock` for Pod IPs or host entities
    (NodePort). The exercise now uses external IPs (`1.1.1.1` allowed,
    `1.0.0.1` denied) with `nc`, without following the HTTPS redirect.
11. **N07** — the hostname jsonpath used `{.}` inside a `range` and returned an
    empty string. Fixed to `{.spec.hostnames[*]}`.
12. **N10** — the validator queried the `db` Service on port 80 instead of
    5432. Fixed.
13. **N12** — `cilium install` fails when the release still exists; the reset
    could leave the CNI broken. Added a `cilium upgrade` fallback in setup and
    reset; README/solution corrected.
14. **ME01** — the broken kubeconfig path is
    `/etc/kubernetes/nonexistent-scheduler.conf` (not `.broken`); fixed in the
    solution. The reset blocked for minutes on a Pending PVC with a
    `pvc-protection` finalizer; finalizers are removed and the five namespaces
    are deleted in parallel (reset ~50 s).
15. **ExamUI** — the UI only discovered `series-[a-z]/question.md`. Adapted to
    the four thematic directories and `README.md`, with `cat README.md` /
    `bash reset.sh` helpers. The `killercoda` series was added to the
    discovery list.

### Killercoda integration fixes

16. **Writable state paths** — many scripts wrote markers and outputs under
    `/root`, which fails for the desktop user `candidate`. Replaced with
    `$HOME/.cka-labs` (markers) and `$HOME` (user deliverables such as
    `argo-helm.yaml`).
17. **Missing prerequisites** — 07/33/46 install the local-path provisioner
    when no default StorageClass exists; 19/44 install ingress-nginx; 16 installs
    metrics-server (with `--kubelet-insecure-tls`); 34/38 install the Argo CD and
    cert-manager CRDs.
18. **15-gateway-api** — required a real controller and asserted
    `Programmed/Accepted`, which cannot pass without one. It now installs the
    CRDs, creates `cka-gateway-class` when no GatewayClass exists, and validates
    the objects structurally.
19. **33-mariadb-persistent-volume** — refused any multi-node cluster. The
    restriction was removed; the hostPath/node-local caveat is documented.
20. **11-troubleshoot-cluster** — `reset.sh` required a manual `NODE_NAME`.
    `setup.sh` now records the worker in `$HOME/.cka-labs/cka-11-worker` and
    checks SSH/sudo access; `reset.sh` reuses it.
21. **07-statefulset** — `reset.sh` failed with `pipefail` when no
    `data-mysql-*` PVC existed. The grep is now tolerant of no match.
22. **Script messages and solutions** — all lab content is now in English.

## Limits and accepted deviations

- **A11 does not downgrade.** The test cluster stayed on v1.37.0 after
  validation. The README documents this: rebuild the Vagrant lab to return to
  v1.36.x, or run A11 last. A12 expects v1.36.7.
- **A12 destroys the cluster.** That is the purpose of the exercise; `reset.sh`
  rebuilds a working 3-node cluster (tested).
- **Image downloads.** During the A11 upgrade the worker nodes had network
  timeouts to `registry.k8s.io` (CoreDNS/kube-proxy); the images were fetched
  and cached and validation passed. This is an environment issue, not a lab
  defect.
- **Gateway API**: without a controller, N07 and 15/43 validate the object
  structure only.
- **N06** requires outbound Internet access to `1.1.1.1:80` and `1.0.0.1:80`.
- **N08, N12 and ME01** are `kubeadm-VMs`; they do not work on a single-node
  Killercoda environment.
- **27-cni-tigera-install** needs a cluster with no CNI and refuses to run on
  the Cilium lab. This is intentional; use a separate disposable cluster.
- **Shared add-ons**: ingress-nginx, MetalLB, metrics-server, the local-path
  provisioner, the Gateway API CRDs, the Argo CD CRDs and the cert-manager CRDs
  may remain installed after `reset.sh`.

## Validator output and clipboard (2026-11-29)

All 87 validators (`troubleshooting/`, `architecture/`, `networking/`,
`mini-exams/`, `killercoda/`) now use the shared checklist in
`lib/common.sh`:

- one green `✔ PASSED` or red `✘ FAILED` line per requirement;
- failures print the expected and the actual value;
- the final line is `X/Y checks passed`; exit code `0` only when all pass;
- colors are disabled when stdout is not a TTY or `NO_COLOR` is set;
- `check "label" command...` evaluates a predicate; `check_eq` and
  `check_contains` are the value and substring variants;
- negative/denial checks are gated on their prerequisite object/Pod so a
  missing resource cannot make them pass vacuously.

Verified: `bash -n` on all 87 validators; all-pass case (9/9), failing case
(0/9), TTY colors, `NO_COLOR`, and the VM run for ME02, T03 and exercise 11.

The ExamUI and remote desktop now support bidirectional clipboard:

- question text and code blocks are selectable; `Ctrl+C` in the task pane also
  pushes the selection to the remote clipboard;
- per-code-block "Copy to desktop" and the "Copy task" button;
- "Copy from desktop" reads the noVNC clipboard and copies it to the host;
- `exam-clipboard.service` (autocutsel) keeps the X11 PRIMARY and CLIPBOARD
  selections synchronized so `Ctrl+Shift+V` works in applications.
  Verified by setting either selection on `DISPLAY=:1` and reading the other.

## Final checks

- `bash -n` on every script: OK.
- Every `setup.sh`/`validate.sh`/`reset.sh` is executable.
- Every unit contains exactly `README.md`, `setup.sh`, `validate.sh`,
  `reset.sh` and `solution.md`.
- The targeted series was executed on the real cluster, not only analysed
  statically; the Killercoda series was checked statically and smoke-tested.
