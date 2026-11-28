# Solution — Volume binding

> À lire après avoir tenté l'exercice.

## Symptôme

Le Deployment `writer` reste bloqué : son Pod est `Pending` et ne démarre
jamais. Le PVC `data` n'est pas `Bound`, alors que le PV `data-pv` existe et est
disponible.

## Diagnostic

### 1. État des objets de stockage

```bash
kubectl -n cka-t11 get pods
kubectl -n cka-t11 get pvc data
kubectl get pv data-pv
```

On observe un PVC `Pending` et un PV `Available`. La capacité demandée par le
PVC ne correspond pas à celle du PV :

```bash
kubectl -n cka-t11 get pvc data -o jsonpath='{.spec.resources.requests.storage}'; echo
kubectl get pv data-pv -o jsonpath='{.spec.capacity.storage}'; echo
```

Le PVC demande `2Gi`, le PV n'offre que `1Gi`. Un PVC ne peut se lier qu'à un PV
dont la capacité est **supérieure ou égale** à la demande ; le PV reste donc
`Available` et le PVC `Pending`.

```bash
kubectl -n cka-t11 describe pvc data
```

Les événements mentionnent l'absence de volume correspondant (par exemple
`no volume plugin matched` / `waiting for a volume to be created` ou une
capacité insuffisante).

### 2. Pourquoi le Pod reste Pending

```bash
kubectl -n cka-t11 describe pod <writer-pod>
kubectl -n cka-t11 get deployment writer \
  -o jsonpath='{.spec.template.spec.nodeSelector}'; echo
```

Le Pod cumule deux causes :

- son PVC n'est pas lié (`pod has unbound immediate PersistentVolumeClaims`) ;
- le template impose `nodeSelector: disk: ssd`, et aucun nœud ne porte ce
  label (`node(s) didn't match Pod's node affinity/selector`).

Il faut donc corriger les deux, sinon le Pod restera Pending même après la
liaison du volume.

### 3. Le volume local

```bash
kubectl get pv data-pv -o yaml
```

Le PV est de type `local` avec une `nodeAffinity` sur
`kubernetes.io/hostname: <node>`. Cette contrainte est portée par le PV : le
scheduler ne placera le Pod que sur ce nœud précis, celui qui contient le
répertoire `/mnt/cka-t11`.

## Correction

### 1. Recréer le PVC avec une taille compatible

Les `requests` d'un PVC sont immuables : on ne peut pas réduire `2Gi` à `1Gi`
par un simple `edit` ou `patch`. Comme le PVC n'est pas lié et que l'application
n'a encore rien écrit, on peut le supprimer sans risque et le recréer :

```bash
kubectl -n cka-t11 delete pvc data
```

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data
  namespace: cka-t11
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: manual
  resources:
    requests:
      storage: 1Gi
```

```bash
kubectl apply -f pvc.yaml
```

Le PVC doit alors se lier au PV `data-pv` (`manual`, `ReadWriteOnce`, 1Gi).

### 2. Retirer le nodeSelector invalide

Le `nodeSelector: disk=ssd` ne correspond à aucun nœud et n'est pas nécessaire :
c'est la `nodeAffinity` du PV local qui doit décider du placement.

```bash
kubectl -n cka-t11 patch deployment writer --type=json \
  -p='[{"op": "remove", "path": "/spec/template/spec/nodeSelector"}]'
```

Ou en éditant le Deployment :

```bash
kubectl -n cka-t11 edit deployment writer
# supprimer les deux lignes :
#     nodeSelector:
#       disk: ssd
```

Le changement de template crée un nouveau ReplicaSet et un nouveau Pod.

> Alternative acceptée : labelliser le nœud cible avec `disk=ssd`
> (`kubectl label node "$(cat node.txt)" disk=ssd`). Le Pod serait alors
> planifiable, et la `nodeAffinity` du PV le forcerait de toute façon sur ce
> même nœud. Supprimer le sélecteur est cependant plus propre, car il
> n'exprime aucune contrainte réelle.

### 3. Ce qu'il ne faut pas faire

- Ne pas créer un PV plus grand : le validateur vérifie que `data-pv` conserve
  sa capacité de `1Gi` et reste lié au PVC `data`.
- Ne pas supprimer `data-pv` ni modifier sa capacité, sa classe, son chemin
  local ou sa `nodeAffinity`.
- Ne pas passer le PVC en `ReadWriteMany` ni changer la classe de stockage : la
  liaison avec ce PV statique échouerait.

## Vérification

```bash
kubectl get pv data-pv
kubectl -n cka-t11 get pvc data
kubectl -n cka-t11 get pods -o wide
kubectl -n cka-t11 exec deploy/writer -- cat /data/ready
```

Attendu :

- `data-pv` est `Bound`, `claimRef` pointe vers `cka-t11/data`, capacité `1Gi` ;
- le PVC `data` est `Bound` ;
- le Pod `writer` est `Running` sur le nœud indiqué dans `node.txt` ;
- `cat /data/ready` affiche `ready`.

## Pourquoi c'est réaliste

- Un PVC ne se lie qu'à un PV de capacité suffisante, de même classe de
  stockage et de mode d'accès compatible. Une demande trop grande laisse le PVC
  `Pending` sans erreur spectaculaire.
- Les requests d'un PVC sont immuables (seule une augmentation est possible, et
  uniquement si la StorageClass le permet). Sur un PV statique `manual`, la
  seule solution est de recréer le PVC.
- Un `nodeSelector` erroné et une `nodeAffinity` de volume local sont deux
  contraintes de placement indépendantes : le scheduler doit satisfaire les
  deux. Un volume `local` n'a de sens que sur le nœud qui héberge réellement les
  données, d'où la `nodeAffinity` obligatoire.
- En production, la création d'un PVC plus gros que le PV existant ou un
  `nodeSelector` oublié après une migration sont des causes fréquentes de Pods
  `Pending` ; `describe pvc` et `describe pod` donnent les deux informations
  complémentaires.
