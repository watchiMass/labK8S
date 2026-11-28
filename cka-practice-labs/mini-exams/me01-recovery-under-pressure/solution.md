# Solution — Recovery under pressure

> À lire après avoir tenté le mini-examen. Les cinq incidents sont indépendants ;
> le validateur attribue les points par tâche.

## Tâche 1 — nœud non Ready (25 points)

Le worker enregistré dans `node.txt` n'est plus Ready.

```bash
NODE=$(cat node.txt)
ssh "$NODE" 'systemctl status kubelet --no-pager; journalctl -u kubelet -n 50 --no-pager'
ssh "$NODE" 'sudo systemctl enable --now kubelet'
kubectl wait node/"$NODE" --for=condition=Ready --timeout=180s
kubectl -n cka-me01-node get pod probe -o wide
```

Le service était arrêté **et** désactivé. `enable --now` restaure l'état
courant et le démarrage au boot. Le Pod `probe` est épinglé au nœud : il
démarre dès que le taint `not-ready` disparaît.

## Tâche 2 — ordonnanceur indisponible (20 points)

Les nouveaux Pods restent Pending. Le Pod statique `kube-scheduler` est en
CrashLoopBackOff à cause d'un chemin de kubeconfig invalide.

```bash
kubectl -n kube-system get pods -l component=kube-scheduler
sudo crictl ps -a --name kube-scheduler --latest -q | xargs -r sudo crictl logs 2>&1 | tail
sudo grep kubeconfig /etc/kubernetes/manifests/kube-scheduler.yaml
# Le manifeste pointe vers /etc/kubernetes/nonexistent-scheduler.conf
sudo sed -i 's#/etc/kubernetes/nonexistent-scheduler.conf#/etc/kubernetes/scheduler.conf#' \
  /etc/kubernetes/manifests/kube-scheduler.yaml
kubectl -n kube-system wait --for=condition=Ready \
  pod -l component=kube-scheduler --timeout=180s
```

Le kubelet recrée le Pod statique dès que le manifeste est corrigé ; aucun
`kubectl apply` n'est nécessaire. `cka-me01-sched/pending` devient alors
Ready.

## Tâche 3 — Service sans réponse (20 points)

Deux pannes dans le Service `cka-me01-svc/web` : le sélecteur ne correspond
pas aux labels des Pods, et le `targetPort` ne correspond pas au port du
conteneur.

```bash
kubectl -n cka-me01-svc get service web -o yaml
kubectl -n cka-me01-svc get pods --show-labels
kubectl -n cka-me01-svc get endpointslices -l kubernetes.io/service-name=web
kubectl -n cka-me01-svc patch service web --type=merge -p \
  '{"spec":{"selector":{"app":"web"},"ports":[{"name":"http","port":80,"targetPort":80}]}}'
kubectl -n cka-me01-svc exec client -- curl -fsS http://web.cka-me01-svc.svc.cluster.local/
```

Ne pas modifier le Deployment : le validateur vérifie l'image et les 2
réplicas.

## Tâche 4 — RBAC (15 points)

Le RoleBinding désigne un ServiceAccount qui n'existe pas (`report-run` au
lieu de `report-runner`).

```bash
kubectl -n cka-me01-rbac logs deploy/reporter --tail=20
kubectl -n cka-me01-rbac describe rolebinding report-runner-binding
kubectl -n cka-me01-rbac patch rolebinding report-runner-binding --type=merge \
  -p '{"subjects":[{"kind":"ServiceAccount","name":"report-runner","namespace":"cka-me01-rbac"}]}'
kubectl auth can-i list pods --as=system:serviceaccount:cka-me01-rbac:report-runner -n cka-me01-rbac
kubectl -n cka-me01-rbac logs deploy/reporter --tail=20 | grep REPORT_OK
```

Le Role est déjà limité à `get`/`list` sur les Pods ; il ne faut pas
l'élargir. Le validateur vérifie aussi que les Secrets restent interdits.

## Tâche 5 — stockage (20 points)

Le PVC demande 2Gi alors que le PV statique fait 1Gi : le binding est
impossible. Le Deployment ajoute un `nodeSelector: disk=ssd` qu'aucun nœud ne
porte.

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

Un PVC ne peut pas être réduit : il faut le supprimer et le recréer avec 1Gi.
Le PV `data-pv` et le Deployment `writer` ne doivent pas être supprimés ; le
validateur vérifie la capacité du PV et l'image du Deployment.

## Barème et vérification

```bash
bash validate.sh
```

Le script affiche un score par tâche et un total sur 100. Il faut 100/100
pour réussir le mini-examen.
