# Solution — Scheduling stall

> À lire après avoir tenté l'exercice.

## Symptôme

Les nouveaux Pods restent en `Pending`. Le Deployment `cka-t06/pending-app`
n'obtient jamais de nœud alors que les nœuds sont `Ready` et que le reste du
plan de contrôle répond normalement à l'API.

## Diagnostic

### 1. Le scheduler est-il vivant ?

```bash
kubectl -n kube-system get pods -l component=kube-scheduler -o wide
kubectl -n kube-system describe pod -l component=kube-scheduler
```

Le Pod statique `kube-scheduler-<nœud>` apparaît en `CrashLoopBackOff` (ou
`Running` mais `0/1 Ready`) et redémarre sans cesse. Les autres composants
(`kube-apiserver`, `etcd`, `kube-controller-manager`) sont sains : le problème
est donc localisé au scheduler.

### 2. Lire les logs du conteneur

```bash
kubectl -n kube-system logs -l component=kube-scheduler --tail=50
```

Si le Pod redémarre trop vite, passer par le runtime de conteneurs :

```bash
sudo crictl ps -a --name kube-scheduler
sudo crictl logs <container-id>
```

On y lit une erreur du type :

```
Error: stat /etc/kubernetes/scheduler.conf.broken: no such file or directory
```

### 3. Inspecter le manifeste statique

```bash
sudo grep -n -- '--kubeconfig' /etc/kubernetes/manifests/kube-scheduler.yaml
```

Le flag a été remplacé :

```yaml
- --kubeconfig=/etc/kubernetes/scheduler.conf.broken
```

alors que le fichier réel est `/etc/kubernetes/scheduler.conf`. Le scheduler ne
peut donc pas contacter l'API et quitte immédiatement.

## Correction

Remettre le chemin correct dans le manifeste statique :

```bash
sudo sed -i \
  's#--kubeconfig=/etc/kubernetes/scheduler.conf.broken#--kubeconfig=/etc/kubernetes/scheduler.conf#' \
  /etc/kubernetes/manifests/kube-scheduler.yaml
```

Ou éditer le fichier :

```bash
sudo vi /etc/kubernetes/manifests/kube-scheduler.yaml
# remplacer --kubeconfig=/etc/kubernetes/scheduler.conf.broken
# par         --kubeconfig=/etc/kubernetes/scheduler.conf
```

Aucun `kubectl apply` n'est nécessaire : le kubelet surveille le répertoire
`/etc/kubernetes/manifests` et recrée le Pod statique dès que le contenu du
manifeste change. Le nouveau conteneur démarre avec le bon kubeconfig.

Si le fichier `scheduler.conf` avait réellement disparu (à vérifier avec
`sudo ls -l /etc/kubernetes/scheduler.conf`), on pourrait le régénérer avec
`sudo kubeadm init phase kubeconfig scheduler` — ce n'est pas le cas ici.

## Vérification

```bash
kubectl -n kube-system get pods -l component=kube-scheduler
kubectl -n cka-t06 get deployment pending-app
kubectl -n cka-t06 get pods -l app=pending-app -o wide
```

Le scheduler doit être `1/1 Running`, le Deployment `1/1 READY` et le Pod
`Running`, avec une colonne `NODE` renseignée (il a bien été planifié).

## Pourquoi c'est réaliste

- Le scheduler, l'apiserver, le controller-manager et etcd sont des **Pods
  statiques** : leurs manifestes vivent dans `/etc/kubernetes/manifests` et le
  kubelet les recrée automatiquement. Une faute de frappe dans un flag suffit à
  casser la planification de tout le cluster.
- Comme le scheduler ne s'exécute plus, aucun Pod ne reçoit de `nodeName` :
  tous les nouveaux Pods restent `Pending`, y compris ceux des autres
  namespaces, même si le reste du plan de contrôle est sain.
- `kubectl delete pod` sur un Pod statique ou `kubeadm reset` ne répare pas un
  manifeste erroné et peut aggraver la situation. Corriger le fichier est la
  réparation minimale et suffisante.
