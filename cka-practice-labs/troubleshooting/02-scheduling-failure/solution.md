# Solution — Batch workload placement

> À lire après avoir tenté l'exercice.

## Symptôme

Le Pod du Deployment `batch-worker` (namespace `cka-t02`) reste `Pending` et
le Deployment affiche `0/1` réplica prêt. Aucun conteneur ne démarre, alors que
l'image et le Pod lui-même ne posent pas de problème.

## Diagnostic

### 1. Observer le Pod et ses événements

```bash
NODE=$(cat node.txt)
kubectl -n cka-t02 get pods -o wide
kubectl -n cka-t02 describe pod -l app=batch-worker
```

La section `Events` contient un message du type :

```text
Warning  FailedScheduling  0/3 nodes are available:
1 node(s) had untolerated taint {dedicated: special}, 2 node(s) didn't match Pod's node affinity/selector.
```

Le Pod n'est donc pas rejeté par une contrainte d'attraction
(`nodeSelector`/`nodeAffinity`) mais par une **tolérance manquante** face à un
taint.

### 2. Vérifier le taint du nœud réservé

```bash
kubectl describe node "$NODE" | sed -n '/Taints/,/Unschedulable/p'
```

Le nœud porte bien :

```text
Taints: dedicated=special:NoSchedule
```

Ce taint signifie : « n'accepte que les Pods qui tolèrent explicitement
`dedicated=special:NoSchedule` ». C'est la réservation du nœud pour les charges
batch ; elle doit rester en place.

### 3. Vérifier la spécification du Pod

```bash
kubectl -n cka-t02 get deployment batch-worker \
  -o jsonpath='{.spec.template.spec.tolerations}'; echo
```

Le Deployment ne déclare aucune tolérance pour `dedicated=special` (sur un
environnement mono-nœud, il ne déclare que la tolérance du plan de contrôle).
Le scheduler refuse donc le placement.

## Correction

Ajouter une tolérance au template du Pod, **sans toucher au nœud ni au taint**.
Le plus lisible est d'éditer le Deployment :

```bash
kubectl -n cka-t02 edit deployment batch-worker
```

et d'ajouter sous `spec.template.spec` :

```yaml
      tolerations:
        - key: dedicated
          operator: Equal
          value: special
          effect: NoSchedule
```

Sur un environnement mono-nœud, le template contient déjà la tolérance du plan
de contrôle. Il faut **conserver** cette entrée et ajouter la nouvelle, par
exemple :

```yaml
      tolerations:
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
        - key: dedicated
          operator: Equal
          value: special
          effect: NoSchedule
```

La même modification peut être appliquée sans édition interactive avec un
patch fusion qui fournit les deux tolérances (une tolérance supplémentaire pour
le plan de contrôle est sans effet sur un worker) :

```bash
kubectl -n cka-t02 patch deployment batch-worker --type=merge -p '
spec:
  template:
    spec:
      tolerations:
        - key: dedicated
          operator: Equal
          value: special
          effect: NoSchedule
        - key: node-role.kubernetes.io/control-plane
          operator: Exists
          effect: NoSchedule
'
```

`operator: Equal` avec `value: special` correspond exactement au taint
`dedicated=special`. `effect: NoSchedule` doit être précisé : une tolérance sans
`effect` couvre tous les effets, mais l'exprimer explicitement est plus clair.

### Pourquoi ne pas retirer le taint ?

Le taint est la **réservation** du nœud pour les charges batch. Le retirer
« résoudrait » le Pending en autorisant n'importe quel Pod à s'y placer, ce qui
viole l'objectif d'exploitation et l'énoncé. Le validateur vérifie d'ailleurs
que le taint est toujours présent.

### Taint, tolérance, nodeSelector : qui fait quoi ?

- `nodeSelector`/`nodeAffinity` **attirent** un Pod vers certains nœuds.
- Un taint **repousse** les Pods d'un nœud.
- Une tolérance **autorise** un Pod à ignorer un taint donné ; elle ne force
  pas le placement sur ce nœud.

Ici, le nœud est réservé par un taint ; il suffit donc d'autoriser le Pod à le
tolérer. Aucun `nodeName` n'est nécessaire : forcer le nom du nœud contourne le
scheduler et masquerait le vrai mécanisme.

## Vérification

```bash
kubectl -n cka-t02 get pods -o wide
kubectl -n cka-t02 rollout status deployment/batch-worker
kubectl -n cka-t02 describe pod -l app=batch-worker | tail -n 20
bash validate.sh
```

Résultat attendu :

- le Pod est `Running` avec `NODE` dans la colonne `NODE` ;
- `1/1` réplica prêt ;
- `describe node "$NODE"` montre toujours `dedicated=special:NoSchedule` ;
- les événements de scheduling ne mentionnent plus de taint non toléré.

## Pourquoi c'est réaliste

- Réserver des nœuds à une classe de charge (batch, GPU, base de données) via
  des taints est une pratique courante ; oublier la tolérance côté workload
  produit exactement ce `Pending`.
- Le message d'événement est la source d'information la plus fiable : il
  distingue immédiatement une contrainte d'affinité d'un taint non toléré.
- Retirer le taint est le réflexe dangereux : il rétablit le scheduling au prix
  de la garantie d'isolation. L'examen vérifie que le candidat corrige le
  workload, pas l'infrastructure.
