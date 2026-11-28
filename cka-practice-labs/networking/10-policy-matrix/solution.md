# Solution — Policy matrix

> À lire après avoir tenté l'exercice.

## Symptôme

Les quatre namespaces contiennent chacun une NetworkPolicy `default-deny`
(`podSelector: {}`, `policyTypes: [Ingress, Egress]`). Tous les flux sont donc
refusés dans les deux sens : `front` ne joint ni `api` ni `db`, `api-client` ne
joint pas `db`, `ops` ne joint rien, et même la résolution DNS échoue puisque
les requêtes vers CoreDNS sont du trafic egress lui aussi bloqué.

Le validateur vérifie le comportement, pas les objets NetworkPolicy créés : il
faut donc ouvrir **exactement** la matrice demandée puis vérifier chaque sens.

## Diagnostic

```bash
kubectl get networkpolicy -A
kubectl -n cka-n10-front get networkpolicy default-deny -o yaml
```

La `default-deny` sélectionne tous les Pods (`podSelector: {}`) et déclare à
la fois `Ingress` et `Egress` avec des listes de règles vides : tout est refusé.

Tester un flux autorisé par la matrice mais encore bloqué :

```bash
kubectl -n cka-n10-front exec front -- \
  wget -q -O - -T 4 http://api.cka-n10-api.svc.cluster.local/
```

La commande expire (ou échoue à résoudre le nom). Vérifier que les Services et
leurs endpoints existent bien, pour écarter un problème de sélecteur :

```bash
kubectl -n cka-n10-api get service api
kubectl -n cka-n10-api get endpointslices -l kubernetes.io/service-name=api
kubectl -n cka-n10-db  get service db
kubectl -n cka-n10-db  get endpointslices -l kubernetes.io/service-name=db
```

Les endpoints sont présents : le blocage vient bien des NetworkPolicies.

Tester le DNS directement :

```bash
kubectl -n cka-n10-front exec front -- \
  nslookup kubernetes.default.svc.cluster.local
```

L'échec est normal : `default-deny` bloque le port 53 en sortie.

## Correction

### Principe

Avec une politique par défaut qui refuse **l'ingress et l'egress**, un flux
n'est autorisé que si **deux** conditions sont réunies :

1. une politique d'**egress** dans le namespace source autorise la destination
   (ou le port 53 pour le DNS) ;
2. une politique d'**ingress** dans le namespace destination autorise la
   source.

Il faut donc, pour chaque flux de la matrice, une règle côté source et une
règle côté destination. Les ports des NetworkPolicies désignent toujours le
**port du conteneur** (`5678` pour `api`, `5432` pour `db`), jamais le port du
Service.

Le label `kubernetes.io/metadata.name` est posé automatiquement sur chaque
namespace depuis Kubernetes 1.21 ; il permet d'écrire des `namespaceSelector`
sans étiqueter les namespaces à la main.

### Ingress côté destinations

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow-ingress
  namespace: cka-n10-api
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
    - Ingress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-front
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-ops
      ports:
        - protocol: TCP
          port: 5678
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-allow-ingress
  namespace: cka-n10-db
spec:
  podSelector:
    matchLabels:
      app: db
  policyTypes:
    - Ingress
  ingress:
    - from:
        # AND : Pods app=api-client du namespace cka-n10-api
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-api
          podSelector:
            matchLabels:
              app: api-client
        # OR : n'importe quel Pod du namespace cka-n10-ops
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-ops
      ports:
        - protocol: TCP
          port: 5432
```

Dans une même entrée `from`, `namespaceSelector` et `podSelector` sont
**combinés en ET**. Deux entrées distinctes de la liste `from` sont
**combinées en OU**. C'est ce qui autorise `api-client` (seul client du
namespace `cka-n10-api`) tout en refusant le Pod `api` lui-même.

### Egress côté sources (DNS inclus)

Le DNS est un flux egress vers CoreDNS dans `kube-system` (`k8s-app=kube-dns`,
port 53 UDP et TCP). Sans cette règle, aucun client ne peut résoudre un nom,
même si le flux applicatif est autorisé.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: front-egress
  namespace: cka-n10-front
spec:
  podSelector:
    matchLabels:
      app: front
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-api
          podSelector:
            matchLabels:
              app: api
      ports:
        - protocol: TCP
          port: 5678
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-client-egress
  namespace: cka-n10-api
spec:
  podSelector:
    matchLabels:
      app: api-client
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-db
          podSelector:
            matchLabels:
              app: db
      ports:
        - protocol: TCP
          port: 5432
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-client-egress
  namespace: cka-n10-db
spec:
  podSelector:
    matchLabels:
      app: db-client
  policyTypes:
    - Egress
  egress:
    # DNS uniquement : db-client -> api doit rester refusé.
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: ops-egress
  namespace: cka-n10-ops
spec:
  podSelector:
    matchLabels:
      app: ops
  policyTypes:
    - Egress
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-api
          podSelector:
            matchLabels:
              app: api
      ports:
        - protocol: TCP
          port: 5678
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n10-db
          podSelector:
            matchLabels:
              app: db
      ports:
        - protocol: TCP
          port: 5432
```

Appliquer l'ensemble :

```bash
kubectl apply -f matrix.yaml
```

Les quatre `default-deny` restent en place : les nouvelles politiques ne font
qu'ajouter des autorisations, elles ne remplacent ni ne suppriment la politique
par défaut. Le Pod `front` n'a aucune règle egress vers `cka-n10-db`, et le Pod
`db-client` aucune règle egress vers `cka-n10-api` : ces flux restent refusés.

### Résumé de la matrice

| Source | Destination | Port conteneur | Egress source | Ingress destination |
| --- | --- | --- | --- | --- |
| `front` | `api` | 5678 | `front-egress` | `api-allow-ingress` |
| `api-client` | `db` | 5432 | `api-client-egress` | `db-allow-ingress` |
| `ops` | `api` | 5678 | `ops-egress` | `api-allow-ingress` |
| `ops` | `db` | 5432 | `ops-egress` | `db-allow-ingress` |
| tous les clients | CoreDNS | 53 UDP/TCP | règle DNS de chaque egress | — |

## Vérification

```bash
# Flux autorisés (le corps de la réponse doit être "api" ou "db")
kubectl -n cka-n10-front exec front -- \
  wget -q -O - -T 5 http://api.cka-n10-api.svc.cluster.local/
kubectl -n cka-n10-api exec api-client -- \
  wget -q -O - -T 5 http://db.cka-n10-db.svc.cluster.local/
kubectl -n cka-n10-ops exec ops -- \
  wget -q -O - -T 5 http://api.cka-n10-api.svc.cluster.local/
kubectl -n cka-n10-ops exec ops -- \
  wget -q -O - -T 5 http://db.cka-n10-db.svc.cluster.local/

# Flux refusés (doivent expirer)
kubectl -n cka-n10-front exec front -- \
  wget -q -O - -T 4 http://db.cka-n10-db.svc.cluster.local/
kubectl -n cka-n10-db exec db-client -- \
  wget -q -O - -T 4 http://api.cka-n10-api.svc.cluster.local/

# DNS depuis chaque client
for ns_pod in cka-n10-front:front cka-n10-api:api-client \
              cka-n10-db:db-client cka-n10-ops:ops; do
  ns=${ns_pod%%:*}
  pod=${ns_pod##*:}
  kubectl -n "$ns" exec "$pod" -- nslookup kubernetes.default.svc.cluster.local
done

# Les default-deny sont toujours là
kubectl get networkpolicy -A
```

`bash validate.sh` doit afficher uniquement des lignes `[PASS]`.

## Pourquoi c'est réaliste

- Le modèle « deny by default puis autoriser explicitement » est la base d'une
  segmentation zero-trust : une politique oubliée d'un côté (ingress ou egress)
  suffit à casser un flux, ce qui explique la majorité des incidents
  NetworkPolicy en production.
- Beaucoup d'équipes oublient que le **DNS est du trafic egress** : la panne se
  manifeste par des timeouts applicatifs alors que les règles « métier »
  semblent correctes.
- Les ports d'une NetworkPolicy ciblent le port du conteneur, pas le port du
  Service. Confondre `80` (Service `api`) et `5678` (conteneur `http-echo`) est
  une erreur classique.
- La sémantique ET/OU de `from` (`namespaceSelector` + `podSelector` dans une
  même entrée = ET, entrées séparées = OU) est explicitement testée en CKA.
