# Solution — Catalog rollout blocked

> À lire après avoir tenté l'exercice.

## Symptôme

Le Deployment `catalog` (namespace `cka-t04`, 2 réplicas) ne termine pas son
rollout : `kubectl get deployment` affiche `0/2`, et aucun Pod ne devient
disponible. Les Pods existent mais les conteneurs ne démarrent jamais.

## Diagnostic

### 1. État du Deployment et des Pods

```bash
kubectl -n cka-t04 get deployment catalog
kubectl -n cka-t04 get pods -o wide
kubectl -n cka-t04 get rs
```

Les Pods sont en `ErrImagePull` ou `ImagePullBackOff`. Le Deployment reste à
`0/2` réplicas prêts et son `rollout status` ne progresse pas.

### 2. Lire les événements du Pod

```bash
kubectl -n cka-t04 describe pod -l app=catalog
```

La section `Events` est la source la plus directe :

```text
Warning  Failed      Failed to pull image "nginx:1.27.9-alpine": ...
  manifest unknown / not found
Warning  Failed      Error: ErrImagePull
Warning  BackOff     Back-off pulling image "nginx:1.27.9-alpine"
```

`manifest unknown` (ou `not found`) signifie que **le tag demandé n'existe pas
dans le registre**. Ce n'est ni un problème d'authentification
(`ImagePullSecret`), ni un problème réseau : le registre répond mais ne connaît
pas cette étiquette.

### 3. Confirmer l'image demandée

```bash
kubectl -n cka-t04 get deployment catalog \
  -o jsonpath='{.spec.template.spec.containers[*].image}'; echo
```

Le Deployment référence `nginx:1.27.9-alpine`, alors que l'image approuvée est
`nginx:1.27-alpine`. Le tag `1.27.9-alpine` n'a jamais été publié.

### 4. Pourquoi le rollout est bloqué

L'image fait partie du `spec.template` du Pod. Kubernetes ne peut pas démarrer
un conteneur dont l'image est introuvable, donc aucun Pod du nouveau
ReplicaSet ne devient prêt. Le Deployment ne peut pas atteindre le nombre de
réplicas disponibles et le rollout reste en attente indéfiniment (il ne
« échoue » pas avec un code d'erreur : il attend).

## Correction

Mettre à jour l'image du conteneur `catalog` vers le tag approuvé :

```bash
kubectl -n cka-t04 set image deployment/catalog catalog=nginx:1.27-alpine
```

Cette commande modifie le `spec.template`, crée un nouveau ReplicaSet et
déclenche un rollout de type `RollingUpdate`. Les anciens Pods en échec sont
remplacés progressivement par des Pods capables de tirer l'image.

Équivalent en édition ou en patch :

```bash
kubectl -n cka-t04 edit deployment catalog
# ou
kubectl -n cka-t04 patch deployment catalog --type=merge -p '
spec:
  template:
    spec:
      containers:
        - name: catalog
          image: nginx:1.27-alpine
'
```

Le patch fusion ci-dessus doit conserver le nom du conteneur (`catalog`) pour
cibler le bon élément ; l'édition interactive est souvent plus sûre pour une
liste de conteneurs.

Suivre le rollout :

```bash
kubectl -n cka-t04 rollout status deployment/catalog
```

Le nombre de réplicas (2) ne doit pas être modifié et il ne faut pas créer un
second Deployment : le correctif porte sur le template existant.

## Vérification

```bash
kubectl -n cka-t04 get deployment catalog
kubectl -n cka-t04 get pods -o wide
kubectl -n cka-t04 describe pod -l app=catalog | tail -n 25
bash validate.sh
```

Résultat attendu :

- Deployment `catalog` : `2/2` réplicas prêts, image
  `nginx:1.27-alpine` ;
- deux Pods `Running` et `Ready`, aucun en `ImagePullBackOff` ni
  `ErrImagePull` ;
- `kubectl rollout status deployment/catalog` se termine avec succès ;
- les événements ne montrent plus d'échec de téléchargement d'image.

## Pourquoi c'est réaliste

- Un tag erroné (faute de frappe, version inexistante, tag supprimé du
  registre) est l'une des causes les plus fréquentes de rollout bloqué.
- Le Pod reste vivant en `ImagePullBackOff` au lieu d'échouer franchement :
  sans lire les événements, on peut croire à un problème de scheduling ou de
  ressources.
- `kubectl describe pod` et `kubectl rollout status` sont les réflexes
  d'examen : les événements nomment l'image et la raison exacte
  (`manifest unknown`), ce qui évite de chercher au mauvais endroit.
- La correction par `kubectl set image` est atomique, traçable et ne change ni
  le nombre de réplicas ni l'identité du Deployment.
