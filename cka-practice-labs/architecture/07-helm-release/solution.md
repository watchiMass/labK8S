# Solution — Cycle de vie d'une release Helm

> À lire après avoir tenté l'exercice.

## Symptôme

Le chart local `chart/` existe, le namespace `cka-a07` existe, mais aucune
release `storefront` n'est installée. L'objectif est de construire un historique
Helm de trois révisions se terminant sur l'état de la révision 1.

## Diagnostic

```bash
helm -n cka-a07 list
helm -n cka-a07 status storefront
helm -n cka-a07 history storefront
kubectl -n cka-a07 get deployment,service,pods
```

Tant qu'aucune release n'est installée, `helm status` renvoie
`Error: release: not found`. On vérifie aussi le rendu du chart avant de
l'installer :

```bash
helm template storefront ./chart
```

Le rendu doit produire un Deployment avec `replicas: 1`, l'image
`nginx:1.27-alpine` et un Service sur le port 80.

## Correction

### 1. Installer la release avec 2 réplicas (révision 1)

```bash
helm install storefront ./chart -n cka-a07 --set replicaCount=2
```

`--set replicaCount=2` surcharge la valeur `1` de `values.yaml` pour cette
release. Le chart n'est pas modifié : la valeur reste paramétrable.

### 2. Vérifier la révision 1

```bash
helm status storefront -n cka-a07
helm get values storefront -n cka-a07
kubectl -n cka-a07 rollout status deployment/storefront
```

### 3. Passer à 3 réplicas (révision 2)

```bash
helm upgrade storefront ./chart -n cka-a07 --set replicaCount=3
helm history storefront -n cka-a07
```

`helm upgrade` crée une nouvelle révision. Par défaut, les valeurs non
précisées repartent de `values.yaml` du chart ; ici `replicaCount=3` est
explicitement fourni.

### 4. Revenir à la révision 1 (révision 3)

```bash
helm rollback storefront 1 -n cka-a07
helm history storefront -n cka-a07
```

Le rollback ne « supprime » pas la révision 2 : il crée une **nouvelle**
révision 3 dont le contenu (manifests et valeurs) est celui de la révision 1.
C'est pour cela que la révision courante vaut 3 et que `replicaCount` revient
à 2.

### 5. Vérifier l'état final

```bash
helm status storefront -n cka-a07        # STATUS: deployed, REVISION: 3
helm get values storefront -n cka-a07    # replicaCount: 2
kubectl -n cka-a07 get deployment storefront
kubectl -n cka-a07 get pods -l app.kubernetes.io/instance=storefront
```

## Vérification

Le validateur vérifie :

- `helm status` : `STATUS: deployed` et `REVISION: 3` ;
- `helm history` : au moins trois lignes de révision ;
- `helm get values` : `replicaCount: 2` ;
- Deployment `storefront` : 2 réplicas demandées, 2 prêtes, image
  `nginx:1.27-alpine`.

```bash
bash validate.sh
```

## Pourquoi c'est réaliste

- Helm conserve chaque révision dans des Secrets du namespace
  (`sh.helm.release.v1.storefront.vN`). C'est ce qui permet un rollback
  instantané sans reconstruire les manifests à la main.
- Un rollback n'est pas un « undo » destructif : il ajoute une révision, ce
  qui laisse une trace auditable de l'opération.
- Comprendre la précédence des valeurs (`--set` > `-f` > `values.yaml`) évite
  les surprises lors des upgrades. `helm get values` ne montre que les valeurs
  fournies par l'utilisateur, pas toutes les valeurs par défaut du chart.
- Modifier les templates pour y écrire `replicas: 2` « fonctionnerait » une
  fois, mais casserait la paramétrabilité du chart et l'esprit de l'exercice.
