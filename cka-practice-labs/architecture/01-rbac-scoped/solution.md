# Solution — RBAC limité à un namespace

> À lire après avoir tenté l'exercice.

## Symptôme

`dev-alice` est un utilisateur Kubernetes (identité externe, pas un
ServiceAccount) et n'a aucun droit. Toute tentative d'accès renvoie
`Error from server (Forbidden)`, y compris pour lire les Pods de son
namespace `cka-a01`, alors que l'application y tourne normalement.

## Diagnostic

Vérifier d'abord ce que l'utilisateur peut faire, et ce qui existe déjà :

```bash
kubectl auth can-i --list --as=dev-alice -n cka-a01
kubectl get role,rolebinding -n cka-a01
kubectl get clusterrolebinding -o wide | grep -i alice
```

`kubectl auth can-i --list` affiche les règles effectives de l'identité
imitée. Ici la liste est vide : aucun Role ni RoleBinding ne lui accorde de
droit. On vérifie aussi que les objets ciblés existent :

```bash
kubectl -n cka-a01 get configmap app-config
kubectl -n cka-a01 get secret app-secret
```

L'option `--as=dev-alice` utilise l'**impersonation** : l'administrateur
demande à l'API de répondre « comme si » la requête venait de `dev-alice`.
C'est le moyen standard de tester des autorisations sans disposer des
identifiants de l'utilisateur.

## Correction

### Méthode impérative

```bash
kubectl -n cka-a01 create role pod-reader \
  --verb=get,list \
  --resource=pods

kubectl -n cka-a01 create rolebinding alice-pod-reader \
  --role=pod-reader \
  --user=dev-alice
```

### Méthode déclarative

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: cka-a01
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: alice-pod-reader
  namespace: cka-a01
subjects:
  - kind: User
    name: dev-alice
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
```

```bash
kubectl apply -f role-and-binding.yaml
```

Points importants :

- Un **Role** est limité à un namespace. Ses règles ne s'appliquent qu'aux
  ressources de ce namespace (ici `pods`).
- Un **RoleBinding** accorde les permissions du Role à un sujet (User,
  Group ou ServiceAccount) *dans ce namespace*.
- Pour accorder un droit sur une ressource cluster-scoped (Node, PV,
  Namespace…) ou dans tous les namespaces, il faut un **ClusterRole** lié par
  un **ClusterRoleBinding** (voir l'exercice A02). Ici, un RoleBinding suffit
  et évite tout débordement hors de `cka-a01`.
- Le principe du moindre privilège impose de n'accorder que `get` et `list`
  sur `pods` : ni `watch`, ni `create`, ni `delete`, et rien sur `secrets`.

## Vérification

```bash
kubectl auth can-i get pods    --as=dev-alice -n cka-a01   # yes
kubectl auth can-i list pods   --as=dev-alice -n cka-a01   # yes
kubectl auth can-i get secrets --as=dev-alice -n cka-a01   # no
kubectl auth can-i create pods --as=dev-alice -n cka-a01   # no
kubectl auth can-i delete pods --as=dev-alice -n cka-a01   # no
kubectl auth can-i list pods   --as=dev-alice -n default   # no
```

Contrôler aussi les objets :

```bash
kubectl -n cka-a01 get role pod-reader -o yaml
kubectl -n cka-a01 get rolebinding alice-pod-reader -o yaml
```

Le `roleRef` doit pointer vers le Role `pod-reader` et le sujet doit être
`kind: User`, `name: dev-alice`.

## Pourquoi c'est réaliste

- En production, les développeurs reçoivent rarement des droits cluster-wide :
  on crée un Role et un RoleBinding par namespace et par équipe.
- Une erreur classique consiste à créer un ClusterRoleBinding « pour que ça
  marche » : l'utilisateur obtient alors les mêmes droits dans tous les
  namespaces. Le validateur le détecte en testant l'accès dans `default`.
- Tester avec `--as` permet de valider une politique RBAC sans manipuler les
  identifiants réels de l'utilisateur, exactement comme le fait le validateur.
