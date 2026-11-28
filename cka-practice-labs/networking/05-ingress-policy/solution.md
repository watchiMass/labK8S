# Solution — Ingress policy

> À lire après avoir tenté l'exercice.

## Symptôme

Aucun Pod ne parvient à joindre `http://api.cka-n05.svc.cluster.local/`, ni
depuis `frontend`, ni depuis `monitor`. Même les Pods du namespace `cka-n05`
qui devraient être légitimes sont bloqués : la politique `default-deny`
isole toutes les Pods du namespace pour le trafic entrant.

## Diagnostic

### 1. Lister les politiques en place

```bash
kubectl -n cka-n05 get networkpolicy
kubectl -n cka-n05 describe networkpolicy default-deny
```

`default-deny` a `podSelector: {}` (tous les Pods du namespace) et
`policyTypes: [Ingress]` avec `ingress: []`. Une politique dont la liste
`ingress` est vide refuse **tout** trafic entrant : les politiques
NetworkPolicy sont additives et le refus par défaut s'applique dès qu'une
politique sélectionne un Pod. Il n'existe aucune autre politique qui
autoriserait quoi que ce soit.

### 2. Vérifier les labels réellement portés

```bash
kubectl -n cka-n05 get pods --show-labels
kubectl -n cka-n05-mon get pods --show-labels
kubectl get namespace cka-n05-mon --show-labels
```

- Le Pod `api` (créé par le Deployment) porte `app=api`.
- `frontend` porte `role=frontend`, `other` porte `role=other`.
- `monitor` porte `access=monitoring`, `intruder` porte `access=none`.
- Le namespace `cka-n05-mon` porte le label `access=monitoring` (mais
  `intruder` ne porte pas le label de Pod correspondant).

### 3. Vérifier le port réel du conteneur

```bash
kubectl -n cka-n05 get deployment api \
  -o jsonpath='{.spec.template.spec.containers[0].ports[0]}'; echo
kubectl -n cka-n05 get service api -o jsonpath='{.spec.ports[0]}'; echo
```

Le Service expose le port 80 et cible `5678`. Une NetworkPolicy filtre sur le
**port du conteneur** (5678), pas sur le port du Service (80) : c'est `5678`
qu'il faut autoriser.

## Correction

Créer une seule politique `api-allow` qui sélectionne les Pods `api` et
autorise deux sources distinctes en entrée :

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow
  namespace: cka-n05
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              role: frontend
        - namespaceSelector:
            matchLabels:
              access: monitoring
          podSelector:
            matchLabels:
              access: monitoring
      ports:
        - protocol: TCP
          port: 5678
```

```bash
kubectl apply -f api-allow.yaml
```

Points clés de la sémantique :

- Dans **un même élément** de la liste `from`, `podSelector` et
  `namespaceSelector` sont combinés par **ET**. L'élément
  `namespaceSelector: access=monitoring` + `podSelector: access=monitoring`
  n'autorise donc que les Pods `access=monitoring` situés dans un namespace
  `access=monitoring`. `intruder` (`access=none`) est exclu.
- Les éléments **distincts** de `from` sont combinés par **OU**. Le
  `podSelector: role=frontend` seul s'applique au namespace de la politique,
  donc uniquement aux Pods `cka-n05` : `frontend` est autorisé, `other` non.
- Les ports se réfèrent au port du conteneur (`5678`), pas au port du Service.
- `default-deny` n'est pas supprimée : les politiques s'additionnent, le
  trafic est autorisé si **au moins une** politique l'autorise.

## Vérification

```bash
# Autorisé : doit renvoyer "api"
kubectl -n cka-n05 exec frontend -- \
  wget -q -O - -T 5 http://api.cka-n05.svc.cluster.local/

# Autorisé : doit renvoyer "api"
kubectl -n cka-n05-mon exec monitor -- \
  wget -q -O - -T 5 http://api.cka-n05.svc.cluster.local/

# Refusé : doit expirer
kubectl -n cka-n05 exec other -- \
  wget -q -O /dev/null -T 5 http://api.cka-n05.svc.cluster.local/

# Refusé : doit expirer
kubectl -n cka-n05-mon exec intruder -- \
  wget -q -O /dev/null -T 5 http://api.cka-n05.svc.cluster.local/
```

Contrôle final de la politique :

```bash
kubectl -n cka-n05 get networkpolicy
```

`api-allow` et `default-deny` doivent toutes deux être présentes.

## Pourquoi c'est réaliste

- En multi-tenant, on garde une politique de refus par défaut et on ouvre
  explicitement le strict nécessaire. La distinction ET/OU entre
  `namespaceSelector` et `podSelector` est l'un des pièges classiques de
  l'examen : un `namespaceSelector` seul ouvrirait le namespace entier, alors
  qu'ici seul le Pod `monitor` doit passer.
- Filtrer sur le port du conteneur (et non celui du Service) est également une
  erreur fréquente : la politique est évaluée au niveau du Pod, après la
  traduction du Service.
- La vérification par le comportement (requête autorisée/refusée) est
  préférable à la simple inspection du YAML : elle prouve que le CNI applique
  réellement la politique.
