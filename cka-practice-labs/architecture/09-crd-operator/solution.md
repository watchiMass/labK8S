# Solution — CRD et opérateur

> À lire après avoir tenté l'exercice.

## Symptôme

Le bundle `operator/` n'est pas installé : le CRD `widgets.example.com`
n'existe pas, donc l'API refuse les objets `Widget`. Le Deployment
`widget-operator` n'existe pas non plus, et aucun ConfigMap `widget-sample`
n'est produit.

## Diagnostic

```bash
kubectl get crd widgets.example.com
kubectl -n cka-a09 get deployment,serviceaccount,role,rolebinding
kubectl -n cka-a09 get configmaps
ls -l operator/
```

On vérifie aussi le contenu du bundle :

```bash
sed -n '1,80p' operator/crd.yaml
sed -n '1,120p' operator/rbac.yaml
sed -n '1,120p' operator/script-configmap.yaml
sed -n '1,120p' operator/deployment.yaml
cat operator/widget-sample.yaml
```

L'ordre des fichiers compte : si le CRD n'est pas encore *Established*,
l'API ne connaît pas le kind `Widget` et `kubectl apply -f operator/` peut
échouer sur `widget-sample.yaml`.

## Correction

### 1. Installer le CRD en premier

```bash
kubectl apply -f operator/crd.yaml
kubectl wait --for=condition=Established crd/widgets.example.com --timeout=60s
kubectl get crd widgets.example.com
```

`kubectl get crd` doit afficher `Established`. Le CRD enregistre le groupe
`example.com`, la version `v1`, le kind `Widget`, la portée `Namespaced` et un
schéma minimal avec `spec.message` de type chaîne.

### 2. Installer le reste du bundle

```bash
kubectl apply -f operator/
```

Cette commande applique le ServiceAccount, le Role, le RoleBinding, le
ConfigMap du script, le Deployment du contrôleur et le Widget `sample`. Le CRD
est réappliqué sans effet (idempotent).

Si l'on préfère séparer :

```bash
kubectl apply -f operator/rbac.yaml
kubectl apply -f operator/script-configmap.yaml
kubectl apply -f operator/deployment.yaml
kubectl apply -f operator/widget-sample.yaml
```

### 3. Comprendre ce qui a été installé

- **CRD** : étend l'API Kubernetes avec le kind `Widget`. Sans contrôleur, un
  Widget n'est qu'un objet stocké dans etcd ; rien ne le transforme en
  ConfigMap.
- **ServiceAccount `widget-operator`** : identité du Pod contrôleur.
- **Role / RoleBinding** : autorisent le contrôleur à lire les Widgets et à
  créer/mettre à jour les ConfigMaps dans `cka-a09`. `get` sur les ConfigMaps
  est nécessaire à `kubectl apply`, qui lit l'objet avant de le patcher.
- **ConfigMap `widget-operator-script`** : contient la boucle de
  réconciliation, montée dans le Pod sous `/opt/operator/reconcile.sh`.
- **Deployment `widget-operator`** : exécute `/bin/sh` sur ce script avec
  l'image `alpine/k8s:1.36.2`.
- **Widget `sample`** : la ressource désirée, avec `spec.message: hello`.

La boucle fait toutes les deux secondes :

```text
lister les Widgets du namespace
pour chacun :
  lire spec.message
  créer/mettre à jour le ConfigMap widget-<nom> avec data.message
```

C'est le principe de base d'un opérateur : une boucle de contrôle qui compare
l'état désiré (les Widgets) et l'état observé (les ConfigMaps) puis agit.

### 4. Vérifier la réconciliation

```bash
kubectl -n cka-a09 get pods -l app=widget-operator
kubectl -n cka-a09 logs deployment/widget-operator
kubectl -n cka-a09 get widgets.example.com
kubectl -n cka-a09 get configmap widget-sample -o yaml
```

Le ConfigMap `widget-sample` doit apparaître avec :

```yaml
data:
  message: hello
```

## Vérification

```bash
kubectl get crd widgets.example.com -o jsonpath='{.status.conditions[?(@.type=="Established")].status}'; echo
kubectl -n cka-a09 get deployment widget-operator
kubectl -n cka-a09 get widget.example.com sample -o yaml
kubectl -n cka-a09 get configmap widget-sample -o jsonpath='{.data.message}'; echo
```

Attendu : `True`, `1/1`, un Widget `sample` avec `message: hello`, et un
ConfigMap `widget-sample` avec `message=hello`.

## Pourquoi c'est réaliste

- Le motif CRD + CR + contrôleur est exactement celui des opérateurs réels
  (Prometheus, cert-manager, opérateurs de bases de données). La différence
  tient à la complexité du contrôleur, pas au principe.
- Le RBAC au niveau du namespace est le bon périmètre : le contrôleur n'a
  besoin ni des Nodes ni des Secrets, uniquement des Widgets et des
  ConfigMaps de son namespace.
- L'ordre CRD puis CR est une erreur classique : un `kubectl apply` global sur
  un bundle qui contient les deux peut échouer tant que le CRD n'est pas
  *Established*. En production, on sépare souvent l'installation du CRD de
  celle du contrôleur.
- Le contrôleur doit être idempotent : il réapplique le ConfigMap à chaque
  tour et corrige une dérive manuelle. C'est la logique de réconciliation que
  l'on attend d'un opérateur.
