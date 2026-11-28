# Solution — Sauvegarde et restauration etcd

> À lire après avoir tenté l'exercice.

## Symptôme

Le ConfigMap `restore-marker` a été supprimé du namespace `cka-a06`. Aucune
sauvegarde Kubernetes classique ne peut le recréer : il faut restaurer l'état
complet d'etcd à partir d'un snapshot. À la fin, le ConfigMap doit réapparaître
avec `value=42`, et le control plane doit rester sain.

## Diagnostic

### 1. Localiser etcd et son répertoire de données

```bash
kubectl -n kube-system get pods -l component=etcd -o wide
sudo grep -nE -- '--data-dir|mountPath|path:' /etc/kubernetes/manifests/etcd.yaml
```

On retrouve le Pod statique `etcd-<control-plane>`, l'argument
`--data-dir=/var/lib/etcd` et le `hostPath` `/var/lib/etcd` monté dans le
conteneur. etcd est un **static Pod** : c'est le kubelet qui le démarre à
partir des fichiers de `/etc/kubernetes/manifests/`.

### 2. Vérifier la santé d'etcd et l'accès client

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

Le chemin exact des binaires est affiché par `setup.sh`. Les certificats sous
`/etc/kubernetes/pki/etcd/` sont en `0600 root` : les commandes etcd doivent
donc tourner avec `sudo`.

### 3. Constater l'absence du ConfigMap

```bash
kubectl -n cka-a06 get configmap restore-marker
kubectl -n cka-a06 get configmaps
```

`NotFound` est attendu : c'est cet état que le snapshot doit annuler.

## Correction

### 1. Prendre le snapshot

Toujours avant de supprimer quoi que ce soit :

```bash
sudo "$ETCDCTL" --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  snapshot save "$(pwd)/etcd-backup.db"

sudo chown "$(id -un):$(id -gn)" etcd-backup.db
"$ETCDUTL" snapshot status etcd-backup.db
```

`snapshot status` affiche notamment le hash, la révision et le nombre de clés.
Le `chown` n'est pas obligatoire pour la restauration, mais il permet de
relire/valider le fichier sans `sudo`.

### 2. Supprimer le ConfigMap

```bash
kubectl -n cka-a06 delete configmap restore-marker
kubectl -n cka-a06 get configmap restore-marker   # NotFound
```

Cette suppression est volontairement écrite dans etcd : c'est elle que la
restauration doit effacer.

### 3. Arrêter l'apiserver puis etcd

On sort les manifests du répertoire surveillé par le kubelet. Le kubelet
supprime alors les static Pods correspondants.

```bash
sudo mv /etc/kubernetes/manifests/kube-apiserver.yaml /tmp/
sudo mv /etc/kubernetes/manifests/etcd.yaml /tmp/
sleep 10
```

Pourquoi l'apiserver d'abord ? Tant qu'il tourne, il peut écrire dans etcd.
Pendant une restauration, on veut un état figé, sans écriture concurrente :
sinon les données restaurées et les écritures récentes se mélangent et le
résultat n'est plus cohérent (risque de « split-brain » applicatif).

### 4. Restaurer le snapshot dans un nouveau répertoire

```bash
sudo "$ETCDUTL" snapshot restore "$(pwd)/etcd-backup.db" \
  --data-dir /var/lib/etcd-restore
```

`etcdutl snapshot restore` **doit** écrire dans un répertoire neuf. Il refuse
d'écrire par-dessus un répertoire de données existant, car il reconstruit les
fichiers BoltDB et le WAL à partir du snapshot. Le répertoire original
`/var/lib/etcd` reste intact : c'est notre filet de sécurité.

### 5. Pointer le manifest etcd vers le nouveau répertoire

```bash
sudo sed -i 's#/var/lib/etcd#/var/lib/etcd-restore#g' /tmp/etcd.yaml
sudo grep -nE -- '--data-dir|mountPath|path:' /tmp/etcd.yaml
```

La substitution touche les trois endroits cohérents du manifest :

```yaml
- --data-dir=/var/lib/etcd-restore
  volumeMounts:
  - mountPath: /var/lib/etcd-restore
    name: etcd-data
  volumes:
  - hostPath:
      path: /var/lib/etcd-restore
```

Modifier seulement `--data-dir` ne suffit pas : le `hostPath` continuerait de
monter l'ancien répertoire dans le conteneur.

### 6. Redémarrer etcd, puis l'apiserver

```bash
sudo mv /tmp/etcd.yaml /etc/kubernetes/manifests/etcd.yaml
sleep 15
sudo mv /tmp/kube-apiserver.yaml /etc/kubernetes/manifests/kube-apiserver.yaml
```

Le kubelet recrée les Pods dès que les manifests réapparaissent. etcd doit
être opérationnel avant l'apiserver, sinon ce dernier boucle en erreur de
connexion. On peut suivre le démarrage avec :

```bash
kubectl -n kube-system get pods -l component=etcd -w
sudo journalctl -u kubelet -n 50 --no-pager
```

### 7. Attendre l'API

```bash
kubectl get --raw=/readyz
```

Tant que l'apiserver redémarre, la commande peut échouer quelques secondes.

## Vérification

```bash
kubectl -n cka-a06 get configmap restore-marker -o jsonpath='{.data.value}'; echo
kubectl get namespace cka-a06
kubectl -n kube-system get pods -l component=etcd
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl get --raw=/readyz && echo
"$ETCDUTL" snapshot status etcd-backup.db
```

Attendu :

- `42` pour `data.value` ;
- namespace et ConfigMap présents ;
- Pods `etcd` et `kube-apiserver` `Running` et `Ready` ;
- `/readyz` renvoie `ok` ;
- le snapshot est lisible par `etcdutl`.

## Pourquoi c'est réaliste

- etcd est l'unique source de vérité du cluster. Une suppression accidentelle
  d'objet, une corruption ou un disque perdu se répare par restauration d'un
  snapshot, pas par `kubectl apply`.
- La restauration etcd est **globale** : elle ramène tous les objets à la
  révision du snapshot. C'est pour cela qu'on la pratique sur un cluster
  isolé ou après avoir arrêté les contrôleurs qui écrivent.
- La restauration se fait toujours vers un **nouveau** répertoire de données,
  puis on modifie le `hostPath` et `--data-dir` du static Pod. C'est un piège
  classique de l'examen : oublier le `hostPath` donne un etcd qui démarre mais
  relit les anciennes données.
- Arrêter l'apiserver avant etcd évite des écritures pendant l'opération et
  empêche l'apiserver de servir un état incohérent après le basculement.
- Les manifests statiques sont la seule façon de piloter les composants du
  control plane dans un cluster kubeadm : les déplacer hors du répertoire est
  l'équivalent d'un `systemctl stop`, et les remettre est un `start`.
