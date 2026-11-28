# Solution — Egress policy

> À lire après avoir tenté l'exercice.

## Symptôme

Le Pod `client` ne joint ni le Service `api`, ni DNS, ni l'IP externe
`1.1.1.1`. La NetworkPolicy `default-deny-egress` de `cka-n06` bloque tout le
trafic sortant : dès qu'une politique `Egress` sélectionne un Pod, seules les
règles explicitement autorisées passent.

## Diagnostic

```bash
kubectl -n cka-n06 get networkpolicy
kubectl -n cka-n06 describe networkpolicy default-deny-egress
kubectl -n cka-n06 exec client -- nslookup api.cka-n06-target.svc.cluster.local
kubectl -n cka-n06 exec client -- wget -qO- -T 3 http://api.cka-n06-target.svc.cluster.local/
kubectl -n cka-n06 exec client -- sh -c \
  "printf 'GET / HTTP/1.0\r\nHost: 1.1.1.1\r\n\r\n' | nc -w 5 1.1.1.1 80"
```

Les trois premiers échouent (DNS, HTTP, connexion TCP). Sans la politique,
`1.1.1.1:80` répond et `api` est joignable.

## Correction

Une seule NetworkPolicy peut ajouter plusieurs règles `egress` ; les règles de
plusieurs politiques qui sélectionnent le même Pod sont **additives**.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: client-egress
  namespace: cka-n06
spec:
  podSelector:
    matchLabels:
      app: client
  policyTypes:
    - Egress
  egress:
    # 1. DNS cluster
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
    # 2. Service api par selecteurs
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: cka-n06-target
          podSelector:
            matchLabels:
              app: api
      ports:
        - protocol: TCP
          port: 5678
    # 3. IP externe autorisee
    - to:
        - ipBlock:
            cidr: 1.1.1.1/32
      ports:
        - protocol: TCP
          port: 80
```

```bash
kubectl apply -f client-egress.yaml
```

## Vérification

```bash
kubectl -n cka-n06 exec client -- nslookup api.cka-n06-target.svc.cluster.local
kubectl -n cka-n06 exec client -- wget -qO- http://api.cka-n06-target.svc.cluster.local/
kubectl -n cka-n06 exec client -- sh -c \
  "printf 'GET / HTTP/1.0\r\nHost: 1.1.1.1\r\n\r\n' | nc -w 5 1.1.1.1 80"
kubectl -n cka-n06 exec client -- sh -c \
  "printf 'GET / HTTP/1.0\r\nHost: 1.0.0.1\r\n\r\n' | nc -w 5 1.0.0.1 80"
```

La troisième commande affiche une ligne `HTTP/1.1 301` (ou `HTTP/1.0 301`) :
TCP/80 vers 1.1.1.1 est autorisé. La quatrième ne renvoie rien : 1.0.0.1 est
bloqué par le default-deny. La politique `default-deny-egress` doit toujours
exister.

## Pourquoi c'est réaliste

- **DNS est du trafic egress** : sans règle vers `kube-dns` sur UDP/TCP 53,
  même les noms de Services ne se résolvent pas. C'est l'erreur la plus
  fréquente avec un default-deny egress.
- **`ipBlock` sert aux adresses externes** (API tierce, base de données hors
  cluster, plage CIDR d'un partenaire). Cilium applique les `ipBlock` au trafic
  hors cluster ; pour un Pod du cluster, on utilise des sélecteurs
  d'endpoints/identités. L'exercice fait donc la distinction entre les deux
  mécanismes.
- **`nc` plutôt que `wget`** : `1.1.1.1:80` répond par une redirection HTTP
  vers HTTPS. `wget` suivrait la redirection vers le port 443 (non autorisé) et
  donnerait un faux négatif. `nc` lit la ligne de statut et prouve que seul le
  port 80 a été ouvert.
- Le `/32` limite l'autorisation à une seule adresse ; `1.0.0.1` reste bloqué
  par le default-deny.
- Les règles de plusieurs politiques sont cumulatives : conserver
  `default-deny-egress` et ajouter une politique d'autorisation est la bonne
  approche. Supprimer le default-deny « solutionnerait » l'exercice mais
  ouvrirait tout le trafic, ce que le validateur détecte.
