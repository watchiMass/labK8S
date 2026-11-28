# Solution — Maintenance d'un worker

> À lire après avoir tenté l'exercice.

## Symptôme

Il n'y a pas de panne : le cluster et l'application sont sains. L'objectif est
une opération d'exploitation planifiée. Le worker indiqué dans `node.txt` doit
être retiré du service (maintenance matérielle, mise à jour du système, etc.)
sans interrompre l'application : `web` doit rester à 4/4 Ready.

## Diagnostic

Identifier le nœud et l'état actuel :

```bash
NODE=$(cat node.txt)
kubectl get nodes
kubectl get pods -n cka-a03 -o wide
kubectl -n cka-a03 get deployment web
```

Vérifier la répartition avant l'opération :

```bash
kubectl -n cka-a03 get pods -l app=web \
  -o custom-columns=NAME:.metadata.name,NODE:.spec.nodeName,READY:.status.containerStatuses[0].ready
```

Avec les `topologySpreadConstraints` (maxSkew 1 sur `kubernetes.io/hostname`,
`DoNotSchedule`) et deux workers, les 4 Pods sont répartis 2/2. Après le
drain, les 4 Pods se replacent sur le worker restant : le scheduler exclut les
nœuds non schedulables des domaines de topologie, la contrainte reste donc
satisfiable.

## Correction

### 1. Cordonner le worker

```bash
kubectl cordon "$NODE"
```

`cordon` marque le Node `spec.unschedulable: true`. Les Pods existants
continuent de tourner ; seuls les nouveaux placements sont refusés.

### 2. Vider le worker

```bash
kubectl drain "$NODE" \
  --ignore-daemonsets \
  --delete-emptydir-data
```

- `drain` **évince** les Pods via l'API d'eviction (`Eviction`), ce qui
  respecte les PodDisruptionBudgets. Il ne s'agit pas d'un `delete` brutal :
  avec un PDB, l'éviction attend que le budget le permette.
- `--ignore-daemonsets` est obligatoire lorsque des DaemonSets existent
  (`kube-proxy`, CNI, etc.) : leurs Pods ne peuvent pas être déplacés et
  `drain` refuse de continuer sans ce drapeau. Les Pods de DaemonSet restent
  sur le nœud.
- `--delete-emptydir-data` autorise la suppression des Pods qui utilisent des
  volumes `emptyDir` (les données de ces volumes sont perdues, ce qui est
  attendu pour un Pod éphémère).
- Si un Pod n'est contrôlé par aucun contrôleur (Pod « nu »), `drain` s'arrête
  et demande `--force`. Il n'y en a pas ici.
- Il n'y a **aucun PDB** dans cet exercice : l'éviction n'est pas bloquée.

### 3. Vérifier le replacement

```bash
kubectl get nodes
kubectl -n cka-a03 get pods -l app=web -o wide
kubectl -n cka-a03 rollout status deployment/web
```

Le nœud doit être `SchedulingDisabled`, les 4 Pods `Running` sur l'autre
worker, et le Deployment 4/4 Ready.

### 4. À la fin de la maintenance : uncordon

```bash
kubectl uncordon "$NODE"
```

`uncordon` remet `spec.unschedulable` à `false` ; le nœud redevient éligible
et les Pods peuvent revenir lors des prochains placements. **Cet exercice
demande de laisser le nœud en maintenance** : ne pas exécuter `uncordon` avant
la validation. C'est `reset.sh` qui le fera.

## Vérification

```bash
NODE=$(cat node.txt)
kubectl get node "$NODE" -o jsonpath='{.spec.unschedulable}'; echo   # true
kubectl -n cka-a03 get pods -o wide                                  # aucun Pod sur $NODE
kubectl -n cka-a03 get deployment web                                # 4/4 READY
```

Le validateur vérifie exactement : nœud non schedulable, aucun Pod de
`cka-a03` sur ce nœud, Deployment toujours à 4 réplicas `nginx:1.27-alpine`
avec 4 réplicas prêts, et les 4 Pods sur d'autres nœuds.

## Pourquoi c'est réaliste

- La maintenance d'un nœud est une opération courante : `cordon` puis `drain`
  est la séquence standard, suivie d'`uncordon` une fois le nœud remis en
  service.
- `drain` repose sur l'API d'eviction, pas sur une suppression directe : c'est
  ce qui permet aux PDB de protéger la disponibilité. Sans PDB, l'application
  peut perdre brièvement des réplicas ; avec un PDB bien réglé, le drain
  attend.
- Les DaemonSets sont speciaux : leurs Pods sont liés au nœud et ne peuvent
  pas être réassignés ; c'est pourquoi `--ignore-daemonsets` est nécessaire.
- La contrainte de topologie garantit ici que l'application reste disponible
  malgré la perte d'un worker, à condition de ne pas réduire les réplicas ni
  modifier l'image.
