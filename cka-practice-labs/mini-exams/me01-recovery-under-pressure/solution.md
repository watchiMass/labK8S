# Solution — Recovery under pressure

> Read this after attempting the mini-exam. The five incidents are independent;
> the validator awards points per task.

## Task 1 — Node not Ready (25 points)

The worker registered in `node.txt` is no longer Ready.

```bash
NODE=$(cat node.txt)
ssh "$NODE" 'systemctl status kubelet --no-pager; journalctl -u kubelet -n 50 --no-pager'
ssh "$NODE" 'sudo systemctl enable --now kubelet'
kubectl wait node/"$NODE" --for=condition=Ready --timeout=180s
kubectl -n cka-me01-node get pod probe -o wide
```

The service was stopped **and** disabled. `enable --now` restores the current
state and startup at boot. The `probe` Pod is pinned to the node: it
starts as soon as the `not-ready` taint disappears.

## Task 2 — Scheduler unavailable (20 points)

New Pods stay Pending. The static `kube-scheduler` Pod is in
CrashLoopBackOff because of an invalid kubeconfig path.

```bash
kubectl -n kube-system get pods -l component=kube-scheduler
sudo crictl ps -a --name kube-scheduler --latest -q | xargs -r sudo crictl logs 2>&1 | tail
sudo grep kubeconfig /etc/kubernetes/manifests/kube-scheduler.yaml
# The manifest points to /etc/kubernetes/nonexistent-scheduler.conf
sudo sed -i 's#/etc/kubernetes/nonexistent-scheduler.conf#/etc/kubernetes/scheduler.conf#' \
  /etc/kubernetes/manifests/kube-scheduler.yaml
kubectl -n kube-system wait --for=condition=Ready \
  pod -l component=kube-scheduler --timeout=180s
```

The kubelet recreates the static Pod as soon as the manifest is fixed; no
`kubectl apply` is needed. `cka-me01-sched/pending` then becomes
Ready.

## Task 3 — Service not responding (20 points)

Two faults in the `cka-me01-svc/web` Service: the selector does not match
the Pod labels, and the `targetPort` does not match the container
port.

```bash
kubectl -n cka-me01-svc get service web -o yaml
kubectl -n cka-me01-svc get pods --show-labels
kubectl -n cka-me01-svc get endpointslices -l kubernetes.io/service-name=web
kubectl -n cka-me01-svc patch service web --type=merge -p \
  '{"spec":{"selector":{"app":"web"},"ports":[{"name":"http","port":80,"targetPort":80}]}}'
kubectl -n cka-me01-svc exec client -- curl -fsS http://web.cka-me01-svc.svc.cluster.local/
```

Do not modify the Deployment: the validator checks the image and the 2
replicas.

## Task 4 — RBAC (15 points)

The RoleBinding points to a ServiceAccount that does not exist (`report-run`
instead of `report-runner`).

```bash
kubectl -n cka-me01-rbac logs deploy/reporter --tail=20
kubectl -n cka-me01-rbac describe rolebinding report-runner-binding
kubectl -n cka-me01-rbac patch rolebinding report-runner-binding --type=merge \
  -p '{"subjects":[{"kind":"ServiceAccount","name":"report-runner","namespace":"cka-me01-rbac"}]}'
kubectl auth can-i list pods --as=system:serviceaccount:cka-me01-rbac:report-runner -n cka-me01-rbac
kubectl -n cka-me01-rbac logs deploy/reporter --tail=20 | grep REPORT_OK
```

The Role is already limited to `get`/`list` on Pods; it must not be
widened. The validator also checks that Secrets remain forbidden.

## Task 5 — Storage (20 points)

The PVC requests 2Gi while the static PV is 1Gi: binding is
impossible. The Deployment adds a `nodeSelector: disk=ssd` that no node
carries.

```bash
kubectl -n cka-me01-storage describe pvc data
kubectl -n cka-me01-storage describe pod -l app=writer
kubectl -n cka-me01-storage delete pvc data
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data
  namespace: cka-me01-storage
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  resources:
    requests:
      storage: 1Gi
EOF
kubectl -n cka-me01-storage patch deployment writer --type=json \
  -p '[{"op":"remove","path":"/spec/template/spec/nodeSelector"}]'
kubectl -n cka-me01-storage rollout status deploy/writer --timeout=180s
kubectl -n cka-me01-storage exec deploy/writer -- cat /data/ready
```

A PVC cannot be shrunk: it must be deleted and recreated with 1Gi.
The `data-pv` PV and the `writer` Deployment must not be deleted; the
validator checks the PV capacity and the Deployment image.

## Scoring and verification

```bash
bash validate.sh
```

The script prints a score per task and a total out of 100. You need 100/100
to pass the mini-exam.
