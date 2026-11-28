# Solution — TLS and isolation

> À lire après avoir tenté l'exercice.

## Symptôme

Il n'y a pas de panne injectée : l'exercice demande de construire deux couches
complémentaires sur un Service déjà fonctionnel.

Au départ :

- `client` joint directement `http://web.cka-n11.svc.cluster.local/` en clair ;
- aucun Secret TLS ni Ingress n'existe pour `secure.example.com` ;
- aucun contrôle d'accès ne protège les Pods `web`.

À la fin, le trafic doit passer **uniquement** par le contrôleur ingress-nginx
en HTTPS, et l'accès direct aux Pods `web` doit être refusé.

## Diagnostic

### 1. Vérifier le contrôleur et ses NodePorts

```bash
kubectl -n ingress-nginx get deployment,pods,service ingress-nginx-controller
kubectl -n ingress-nginx get service ingress-nginx-controller \
  -o jsonpath='{.spec.ports[*].name}{"\n"}{.spec.ports[*].nodePort}{"\n"}'
```

Le Service est de type `NodePort`. Le port nommé `https` est celui enregistré
par `setup.sh` dans `https-nodeport.txt` ; l'adresse d'un nœud est dans
`nodeip.txt`. Le contrôleur écoute donc sur
`https://<node-ip>:<https-nodeport>`.

### 2. Vérifier l'état initial

```bash
kubectl -n cka-n11 get ingress,secret
kubectl -n cka-n11 get networkpolicy
```

Rien n'existe encore. Une requête HTTPS vers le contrôleur sans Ingress
correspondant renvoie la page 404 par défaut du contrôleur :

```bash
curl -k --resolve secure.example.com:<port>:<ip> \
  https://secure.example.com:<port>/
```

L'accès direct, lui, fonctionne encore :

```bash
kubectl -n cka-n11 exec client -- \
  wget -q -O - -T 5 http://web.cka-n11.svc.cluster.local/
# web
```

### 3. Comprendre le port ciblé par la politique

Le Service `web` expose le port **80** et le redirige vers le port conteneur
**5678**. Le contrôleur ingress-nginx contacte le Service (port 80), mais la
NetworkPolicy est évaluée sur le Pod, donc sur le port **5678**. Confondre les
deux ports est l'erreur classique ici.

## Correction

### 1. Créer le Secret TLS

```bash
kubectl -n cka-n11 create secret tls web-tls \
  --cert=tls.crt --key=tls.key
```

Le Secret doit être de type `kubernetes.io/tls` et contenir les clés `tls.crt`
et `tls.key`. Les fichiers fournis ont été générés par `setup.sh` avec
OpenSSL :

```bash
openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout tls.key -out tls.crt \
  -subj "/CN=secure.example.com" \
  -addext "subjectAltName=DNS:secure.example.com"
```

### 2. Créer l'Ingress

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web-tls
  namespace: cka-n11
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - secure.example.com
      secretName: web-tls
  rules:
    - host: secure.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: web
                port:
                  number: 80
```

```bash
kubectl apply -f ingress.yaml
```

Points importants :

- `ingressClassName: nginx` est nécessaire : l'IngressClass installée
  s'appelle `nginx` et n'est pas marquée comme classe par défaut par le
  manifeste bare-metal ;
- le bloc `tls` référence le Secret `web-tls` et déclare l'hôte
  `secure.example.com` ;
- le backend cible le **Service** `web` sur son port **80**. La terminaison
  TLS se fait au niveau du contrôleur ; le trafic contrôleur → Pod repart en
  HTTP clair vers `targetPort: 5678`.

### 3. Créer la NetworkPolicy d'isolation

L'isolation se base sur deux éléments :

- la politique sélectionne les Pods `app=web` et n'autorise l'ingress que
  depuis le namespace `ingress-nginx` ;
- le contrôleur s'exécute dans ce namespace et possède l'étiquette automatique
  `kubernetes.io/metadata.name: ingress-nginx` (posée par Kubernetes depuis la
  1.21). Aucune étiquette manuelle n'est requise.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: web-ingress
  namespace: cka-n11
spec:
  podSelector:
    matchLabels:
      app: web
  policyTypes:
    - Ingress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: ingress-nginx
      ports:
        - protocol: TCP
          port: 5678
```

```bash
kubectl apply -f netpol.yaml
```

Le port `5678` est le **port conteneur** de `http-echo`. Comme la politique
sélectionne les Pods `web`, elle bloque aussi le trafic direct venant de
`client` (même namespace, mais pas dans `ingress-nginx`) et tout autre
namespace.

## Vérification

```bash
# 1. HTTPS via le contrôleur : doit renvoyer "web"
curl -k --resolve secure.example.com:<https-nodeport>:<node-ip> \
  https://secure.example.com:<https-nodeport>/
# web

# 2. Accès direct depuis client : doit expirer
kubectl -n cka-n11 exec client -- \
  wget -q -O - -T 4 http://web.cka-n11.svc.cluster.local/
# timeout / échec

# 3. Objets en place
kubectl -n cka-n11 get secret web-tls
kubectl -n cka-n11 get ingress web-tls
kubectl -n cka-n11 get networkpolicy web-ingress
kubectl -n cka-n11 describe ingress web-tls
```

Le validateur vérifie en plus que le Secret contient bien `tls.crt` et
`tls.key`, que l'Ingress possède le bloc TLS et l'hôte attendus, et que l'accès
direct depuis `client` échoue toujours après l'ajout de la politique.

## Pourquoi c'est réaliste

- En production, TLS est presque toujours terminé au niveau de l'Ingress, et
  les applications ne sont pas exposées directement. C'est exactement ce
  modèle que l'exercice reproduit.
- La NetworkPolicy est évaluée au niveau du Pod sur le port du conteneur ;
  oublier la différence entre port du Service et `targetPort` est une source
  d'erreur très fréquente.
- Autoriser uniquement le namespace du contrôleur (`ingress-nginx`) est un
  schéma d'isolation courant : les applications ne sont joignables que par le
  point d'entrée, pas par les autres charges du cluster.
- Le contrôleur ingress-nginx est un Pod ordinaire ; il est donc soumis aux
  NetworkPolicies comme n'importe quel client, ce que beaucoup d'équipes
  découvrent après avoir ajouté une politique trop restrictive.
