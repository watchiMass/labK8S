# Solution — Overlay Kustomize de production

> À lire après avoir tenté l'exercice.

## Symptôme

La base est fonctionnelle mais générique : elle déploie `web`, 1 réplica, avec
l'image `nginx:1.25-alpine`. L'overlay `overlays/prod/kustomization.yaml` ne
contient que le namespace et la référence à la base. Un `kubectl kustomize
overlays/prod` ne produit donc aucune personnalisation.

## Diagnostic

```bash
kubectl kustomize overlays/prod
kubectl apply -k overlays/prod --dry-run=client -o yaml
```

Le rendu montre encore :

- des objets nommés `web` ;
- `replicas: 1` ;
- l'image `nginx:1.25-alpine` ;
- aucun label `tier=frontend`.

La base ne doit pas être modifiée : toutes les différences doivent venir de
l'overlay.

## Correction

Compléter `overlays/prod/kustomization.yaml` :

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: cka-a08

resources:
  - ../../base

namePrefix: prod-

labels:
  - pairs:
      tier: frontend
    includeSelectors: true

images:
  - name: nginx
    newTag: 1.27-alpine

replicas:
  - name: web
    count: 3
```

Puis appliquer :

```bash
kubectl apply -k overlays/prod
```

### Explication de chaque champ

- `namePrefix: prod-` renomme tous les objets de la base et met à jour les
  références internes. Le Deployment et le Service deviennent `prod-web`.
- `labels` avec `includeSelectors: true` ajoute `tier=frontend` aux métadonnées
  et aux sélecteurs. Les Pods créés par le Deployment portent donc le label, et
  les Services continuent de sélectionner les bons Pods. L'ancienne syntaxe
  `commonLabels` fait la même chose mais est dépréciée.
- `images` remplace uniquement le tag de l'image `nginx` ; il ne touche pas à
  la base sur disque.
- `replicas` cible le nom du Deployment **dans la base** (`web`), même après
  l'application du préfixe. Kustomize résout ce nom via l'identité d'origine de
  la ressource.
- `namespace` place tous les objets namespacés dans `cka-a08`.

### Prévisualiser avant d'appliquer

```bash
kubectl kustomize overlays/prod
kubectl diff -k overlays/prod
```

`kubectl kustomize` ne contacte pas l'API : il imprime le YAML final.
`kubectl apply -k` fait le rendu puis l'applique. C'est pour cela qu'il ne faut
pas éditer les objets live à la main : le prochain `apply -k` écraserait ces
modifications.

## Vérification

```bash
kubectl -n cka-a08 get deployment,service,pods -o wide
kubectl -n cka-a08 get deployment prod-web \
  -o jsonpath='{.spec.replicas}{" "}{.spec.template.spec.containers[0].image}{"\n"}'
kubectl -n cka-a08 get pods -l tier=frontend
kubectl -n cka-a08 get service prod-web -o jsonpath='{.metadata.labels.tier}{"\n"}'
grep -n 'image:\|replicas:' base/deployment.yaml
```

Attendu :

- `prod-web` : 3/3 prêts, image `nginx:1.27-alpine` ;
- trois Pods avec le label `tier=frontend` ;
- Service `prod-web` avec `tier=frontend` ;
- la base affiche toujours `nginx:1.25-alpine` et `replicas: 1`.

## Pourquoi c'est réaliste

- Kustomize sépare une base réutilisable (commune à tous les environnements)
  de surcouches par environnement. Modifier la base pour un besoin de prod
  contaminerait dev et staging.
- `namePrefix` permet de faire cohabiter plusieurs environnements dans un même
  cluster ou de rendre les noms explicites.
- `labels` avec `includeSelectors` est le piège classique : ajouter un label
  seulement aux métadonnées ne change pas le sélecteur, et le Service peut ne
  plus router vers les Pods si le sélecteur devient incohérent.
- `kubectl kustomize`/`kubectl diff -k` sont les outils de revue avant
  application, exactement comme un `terraform plan`.
