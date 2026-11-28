# Solution — Accès cluster-wide aux Nodes pour un ServiceAccount

> À lire après avoir tenté l'exercice.

## Symptôme

Le workload d'inventaire tourne sous l'identité
`system:serviceaccount:cka-a02:node-inventory`. Chaque tentative de lister les
Nodes échoue avec `Error from server (Forbidden)` :

```bash
kubectl auth can-i list nodes \
  --as=system:serviceaccount:cka-a02:node-inventory
# no
```

## Diagnostic

```bash
kubectl -n cka-a02 get serviceaccount node-inventory
kubectl auth can-i --list \
  --as=system:serviceaccount:cka-a02:node-inventory
kubectl get clusterrole,clusterrolebinding | grep -i node
```

`kubectl auth can-i --list` ne montre aucune règle : le ServiceAccount
n'a aucun rôle lié. Vérifier aussi qu'aucun RoleBinding ne traîne dans le
namespace :

```bash
kubectl -n cka-a02 get rolebinding
```

Un point clé : **Nodes est une ressource cluster-scoped**. Un Role et un
RoleBinding définis dans `cka-a02` ne peuvent pas accorder de droit sur Nodes,
même si le RoleBinding est correct. Il faut donc un **ClusterRole** et un
**ClusterRoleBinding**.

## Correction

### Méthode impérative

```bash
kubectl create clusterrole node-lister \
  --verb=get,list,watch \
  --resource=nodes

kubectl create clusterrolebinding node-inventory \
  --clusterrole=node-lister \
  --serviceaccount=cka-a02:node-inventory
```

### Méthode déclarative

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: node-lister
rules:
  - apiGroups: [""]
    resources: ["nodes"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: node-inventory
subjects:
  - kind: ServiceAccount
    name: node-inventory
    namespace: cka-a02
roleRef:
  kind: ClusterRole
  name: node-lister
  apiGroup: rbac.authorization.k8s.io
```

```bash
kubectl apply -f clusterrole-and-binding.yaml
```

### Obtenir un token et prouver l'accès

```bash
TOKEN=$(kubectl create token node-inventory -n cka-a02)
kubectl --token="$TOKEN" get nodes
```

`kubectl create token` utilise l'API **TokenRequest** (Kubernetes 1.24+) et
émet un JWT à durée de vie limitée (une heure par défaut). Ce token n'est
jamais stocké dans un Secret. L'ancienne méthode consistait à lire le Secret
`node-inventory-token-xxxxx` associé au ServiceAccount.

Avec le contexte kubeconfig courant, le serveur et l'autorité de certification
sont déjà connus ; `--token` ne remplace que l'authentification. On peut aussi
reconstruire une kubeconfig complète si nécessaire :

```bash
kubectl config set-credentials node-inventory --token="$TOKEN"
kubectl --user=node-inventory get nodes
```

## Vérification

```bash
kubectl auth can-i list  nodes --as=system:serviceaccount:cka-a02:node-inventory  # yes
kubectl auth can-i get   nodes --as=system:serviceaccount:cka-a02:node-inventory  # yes
kubectl auth can-i watch nodes --as=system:serviceaccount:cka-a02:node-inventory  # yes
kubectl auth can-i get secrets --as=system:serviceaccount:cka-a02:node-inventory -n cka-a02  # no
kubectl auth can-i list pods   --as=system:serviceaccount:cka-a02:node-inventory -n cka-a02  # no
kubectl auth can-i delete nodes --as=system:serviceaccount:cka-a02:node-inventory            # no
```

Puis avec le token réel :

```bash
TOKEN=$(kubectl create token node-inventory -n cka-a02)
kubectl --token="$TOKEN" get nodes
```

## Pourquoi c'est réaliste

- Les agents d'inventaire, de supervision ou de découverte (par exemple un
  DaemonSet qui inventorie les nœuds) ont besoin de lire les Nodes, une
  ressource cluster-scoped, sans pour autant pouvoir lire les Secrets.
- L'erreur classique est de créer un Role/RoleBinding dans le namespace : le
  RoleBinding est valide mais n'accorde rien sur Nodes. Le diagnostic
  `auth can-i --list` montre un ensemble vide et oriente vers le périmètre
  cluster-scoped.
- Le ClusterRoleBinding est le seul objet qui accorde un droit à une identité
  hors d'un namespace. Le moindre privilège consiste à limiter les verbes à
  `get`, `list`, `watch` et la ressource à `nodes`.
