# Solution — Access denied

> À lire après avoir tenté l'exercice.

## Symptôme

Les logs du Deployment `reporter` affichent des erreurs `forbidden` :

```bash
kubectl -n cka-t09 logs deployment/reporter --tail=20
```

```
Error from server (Forbidden): pods is forbidden: User
"system:serviceaccount:cka-t09:report-runner" cannot list resource "pods" ...
REPORT_FORBIDDEN
```

## Diagnostic

### 1. Vérifier les permissions du ServiceAccount

```bash
kubectl auth can-i list pods \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09
kubectl auth can-i get pods \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09
```

Les deux réponses sont `no`.

### 2. Inspecter le Role et le RoleBinding

```bash
kubectl -n cka-t09 get role pod-reader -o yaml
kubectl -n cka-t09 get rolebinding report-runner-binding -o yaml
kubectl -n cka-t09 get serviceaccounts
```

Le Role `pod-reader` est correct (`get`, `list` sur `pods`). En revanche, le
sujet du RoleBinding ne correspond à aucun ServiceAccount :

```yaml
subjects:
  - kind: ServiceAccount
    name: report-run
    namespace: cka-t09
```

Le ServiceAccount réel s'appelle `report-runner`. Le binding ne s'applique donc
à personne, et l'API répond `Forbidden`.

## Correction

Corriger le nom du sujet (patch JSON ou édition) :

```bash
kubectl -n cka-t09 patch rolebinding report-runner-binding --type=json -p '
[
  {"op": "replace", "path": "/subjects/0/name", "value": "report-runner"}
]
'
```

Ou supprimer puis recréer le binding :

```bash
kubectl -n cka-t09 delete rolebinding report-runner-binding
kubectl -n cka-t09 create rolebinding report-runner-binding \
  --role=pod-reader \
  --serviceaccount=cka-t09:report-runner
```

Le Role existant limite déjà les permissions à `get`/`list` sur `pods` dans le
namespace `cka-t09` : aucun ClusterRole n'est nécessaire, et il ne faut pas en
créer un (cela donnerait accès dans tous les namespaces).

## Vérification

```bash
kubectl auth can-i list pods \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09       # yes
kubectl auth can-i get secrets \
  --as=system:serviceaccount:cka-t09:report-runner -n cka-t09       # no
kubectl auth can-i list pods \
  --as=system:serviceaccount:cka-t09:report-runner -n default       # no
kubectl -n cka-t09 logs deployment/reporter --tail=10                # REPORT_OK
```

Le reporter finit par journaliser `REPORT_OK` au cycle suivant (5 s).

## Pourquoi c'est réaliste

- Un RoleBinding dont le sujet ne correspond à aucun ServiceAccount est une
  erreur fréquente après un renommage ou un copier-coller : aucune erreur n'est
  signalée à la création, seules les requêtes échouent à l'exécution.
- `kubectl auth can-i --as=...` est l'outil de diagnostic RBAC de référence : il
  évalue exactement ce que l'API répondrait à ce ServiceAccount.
- La distinction Role/ClusterRole est essentielle : un Role et un RoleBinding
  limitent les droits à un namespace, alors qu'un ClusterRoleBinding les étend à
  tout le cluster. L'énoncé exige explicitement le périmètre `cka-t09`.
