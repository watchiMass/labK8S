# Solution — Traffic isolation

> À lire après avoir tenté l'exercice.

## Symptôme

La matrice de connectivité attendue est cassée de deux façons :

- depuis `client`, `nslookup api.cka-t10-app.svc.cluster.local` échoue
  (`can't resolve ...`), donc aucun appel HTTP n'aboutit ;
- depuis `admin`, la résolution DNS fonctionne mais `wget` vers le Service
  reste bloqué puis expire.

Le Pod `blocked` ne joint pas `api`, et doit continuer à ne pas le joindre.

## Diagnostic

### 1. Inventaire des policies

```bash
kubectl -n cka-t10-app get networkpolicy
kubectl -n cka-t10-app get networkpolicy default-deny -o yaml
kubectl -n cka-t10-app get networkpolicy allow-admin -o yaml
kubectl -n cka-t10-app get networkpolicy allow-client-egress -o yaml
```

On observe :

- `default-deny` sélectionne tous les Pods (`podSelector: {}`) et déclare
  `policyTypes: [Ingress, Egress]` sans aucune règle : tout est refusé par
  défaut dans les deux sens ;
- `allow-admin` autorise l'Ingress vers `app=api` depuis les namespaces portant
  le label `access=admin` ;
- `allow-client-ingress` autorise l'Ingress vers `app=api` depuis le Pod
  `app=client` ;
- `allow-client-egress` autorise l'Egress du Pod `app=client` vers `app=api`
  sur le port TCP 5678, et rien d'autre.

Les policies sont **additives** : un flux est autorisé dès qu'une policy qui
sélectionne le Pod possède une règle correspondante. `default-deny` n'annule pas
les autorisations des autres policies.

### 2. Pourquoi `client` ne résout pas

```bash
kubectl -n cka-t10-app exec client -- \
  nslookup api.cka-t10-app.svc.cluster.local
```

La résolution DNS est du trafic **Egress** vers les Pods CoreDNS de
`kube-system` sur le port 53 (UDP et TCP). Or les seules règles Egress qui
sélectionnent `client` sont celles de `allow-client-egress`, limitées à
`app=api:5678`. Le DNS n'est donc pas autorisé et la résolution échoue.

Vérification du côté de la policy :

```bash
kubectl -n cka-t10-app get networkpolicy allow-client-egress -o yaml
```

### 3. Pourquoi `admin` ne joint pas `api`

```bash
kubectl get namespace cka-t10-admin --show-labels
kubectl -n cka-t10-admin exec admin -- \
  nslookup api.cka-t10-app.svc.cluster.local
kubectl -n cka-t10-admin exec admin -- \
  wget -q -O - -T 3 http://api.cka-t10-app.svc.cluster.local/
```

Le DNS fonctionne : il n'existe aucune policy Egress dans `cka-t10-admin`, donc
l'Egress de `admin` n'est pas restreint. En revanche, l'Ingress vers
`app=api` n'est autorisé que depuis les namespaces labellisés `access=admin`
(`allow-admin`). Le namespace `cka-t10-admin` n'a pas ce label : la connexion
TCP est refusée et `wget` expire.

### 4. Pourquoi `blocked` est bien isolé

`blocked` vit dans `cka-t10-blocked`, qui n'est la cible d'aucune règle
d'Ingress de `api`. Même s'il peut résoudre le nom, la connexion à `api` est
refusée. Il ne faut pas ajouter de règle qui l'autoriserait.

## Correction

### 1. Labelliser le namespace admin

Le `namespaceSelector` de `allow-admin` compare des labels portés par l'objet
Namespace lui-même, pas le nom du namespace :

```bash
kubectl label namespace cka-t10-admin access=admin
```

### 2. Autoriser le DNS pour `client`

Ajouter une policy Egress dédiée au Pod `client` vers CoreDNS :

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-client-dns
  namespace: cka-t10-app
spec:
  podSelector:
    matchLabels:
      app: client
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
```

```bash
kubectl apply -f allow-client-dns.yaml
```

Points importants :

- `namespaceSelector` et `podSelector` dans **le même** élément `to` sont
  combinés par un ET : destination dans le namespace `kube-system` **et** Pod
  portant `k8s-app=kube-dns`. Deux éléments distincts dans la liste `to`
  seraient combinés par un OU.
- Depuis Kubernetes 1.21, chaque namespace reçoit automatiquement le label
  `kubernetes.io/metadata.name: <nom>`. On peut aussi poser un label dédié sur
  `kube-system` et l'utiliser.
- Il faut autoriser UDP **et** TCP sur le port 53 : la résolution utilise
  surtout UDP, le TCP servant aux réponses tronquées et aux transferts de zone.

### 3. Ne pas toucher au reste

- `default-deny` doit rester en place : les autorisations s'ajoutent, elles ne
  remplacent pas la policy de refus.
- Ne rien changer dans `cka-t10-blocked` : l'absence de règle d'autorisation
  est précisément ce qui l'isole.
- Ne pas modifier le Deployment `api`.

## Vérification

```bash
# client : DNS puis HTTP
kubectl -n cka-t10-app exec client -- \
  nslookup api.cka-t10-app.svc.cluster.local
kubectl -n cka-t10-app exec client -- \
  wget -q -O - http://api.cka-t10-app.svc.cluster.local/

# admin : DNS puis HTTP
kubectl -n cka-t10-admin exec admin -- \
  nslookup api.cka-t10-app.svc.cluster.local
kubectl -n cka-t10-admin exec admin -- \
  wget -q -O - http://api.cka-t10-app.svc.cluster.local/

# blocked : doit échouer
kubectl -n cka-t10-blocked exec blocked -- \
  wget -q -O - -T 3 http://api.cka-t10-app.svc.cluster.local/
```

Attendu : `client` et `admin` renvoient `api`, `blocked` renvoie une erreur de
connexion ou un timeout. Le validateur vérifie aussi que `default-deny` est
toujours présent et couvre Ingress et Egress.

## Pourquoi c'est réaliste

- Le DNS est du trafic Egress vers `kube-system`. Une policy `default-deny`
  Egress qui autorise une application mais oublie le port 53 produit exactement
  ce symptôme : l'application « ne trouve plus » son Service sans qu'aucune
  règle HTTP ne soit en cause.
- Un `namespaceSelector` porte sur les labels du Namespace, pas sur son nom. Un
  namespace non labellisé est silencieusement exclu, ce qui est une erreur de
  configuration très fréquente.
- Les NetworkPolicies sont additives et sans ordre : la bonne méthode est de
  raisonner en matrice source → destination → port, en gardant une policy de
  refus par défaut et en ajoutant uniquement les flux approuvés.
- L'isolation de `blocked` repose sur l'absence d'autorisation, pas sur une
  règle de refus explicite : c'est le modèle par défaut de Kubernetes.
