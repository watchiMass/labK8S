# Solution — Routage Ingress

> À lire après avoir tenté l'exercice.

## Symptôme

Aucun Ingress n'existe dans `cka-n04`. Les Services `app-a` et `app-b`
répondent à l'intérieur du cluster, mais une requête vers le contrôleur :

```bash
node_ip=$(cat nodeip.txt)
node_port=$(cat nodeport.txt)
kubectl -n cka-n04 exec client -- \
  curl -sS -H 'Host: apps.example.com' "http://${node_ip}:${node_port}/a"
```

renvoie une page `404 Not Found` du backend par défaut d'ingress-nginx. Le
contrôleur est joignable (sinon la connexion serait refusée), mais il n'a
aucune règle pour l'hôte `apps.example.com` et les chemins `/a` et `/b`.

## Diagnostic

### 1. Vérifier le contrôleur et son exposition

```bash
kubectl -n ingress-nginx get deployment,pods,service
kubectl -n ingress-nginx get service ingress-nginx-controller -o yaml
```

Le Deployment `ingress-nginx-controller` est `Available`, et le Service de type
`NodePort` expose le port HTTP 80 sur un NodePort (par exemple `30xxx`). C'est
ce NodePort que le fichier `nodeport.txt` contient.

```bash
kubectl get nodes -o wide
cat nodeip.txt
```

L'IP du fichier est l'InternalIP d'un nœud : le NodePort est ouvert sur tous
les nœuds, donc n'importe quel nœud joignable convient.

### 2. Vérifier les backends

```bash
kubectl -n cka-n04 get deployments,services,endpointslices
kubectl -n cka-n04 get endpointslices -l kubernetes.io/service-name=app-a
kubectl -n cka-n04 get endpointslices -l kubernetes.io/service-name=app-b
```

Les deux Services ont un port 80 qui cible le port 5678 des Pods
`http-echo`, et les EndpointSlices sont remplis. Le problème n'est donc pas
côté Services.

### 3. Vérifier les Ingress

```bash
kubectl -n cka-n04 get ingress
kubectl -n ingress-nginx logs deployment/ingress-nginx-controller --tail=20
```

`kubectl get ingress` ne renvoie rien. Le contrôleur répond quand même, mais
avec son backend par défaut : c'est le comportement attendu quand aucun
`rules[].host` ne correspond à l'en-tête `Host` de la requête.

### 4. Comprendre le rôle de l'en-tête Host

Le trafic arrive sur `IP:NodePort` : il n'y a pas de résolution DNS de
`apps.example.com` impliquée. C'est l'en-tête HTTP `Host` qui porte le nom
demandé. Le contrôleur lit cet en-tête, cherche un Ingress dont `rules[].host`
correspond, puis applique la règle de chemin. D'où l'option `-H` de `curl` :
elle simule un vrai client qui aurait résolu `apps.example.com` vers l'IP du
contrôleur.

## Correction

Créer l'Ingress avec une seule règle d'hôte et deux chemins :

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: apps
  namespace: cka-n04
spec:
  ingressClassName: nginx
  rules:
    - host: apps.example.com
      http:
        paths:
          - path: /a
            pathType: Prefix
            backend:
              service:
                name: app-a
                port:
                  number: 80
          - path: /b
            pathType: Prefix
            backend:
              service:
                name: app-b
                port:
                  number: 80
```

Appliquer :

```bash
kubectl apply -f ingress-apps.yaml
```

### Détails importants

- `metadata.name: apps` et `metadata.namespace: cka-n04` : l'Ingress doit être
  dans le même namespace que les Services qu'il référence (les backends sont
  résolus dans le namespace de l'Ingress).
- `spec.rules[].host: apps.example.com` : correspondance exacte avec l'en-tête
  `Host` (sans le port). Un autre host tombe sur le backend par défaut.
- `pathType: Prefix` : `/a` correspond à `/a`, `/a/`, `/a/foo`, etc. Le
  contrôleur transmet le chemin d'origine au backend ; `http-echo` répond
  `app-a` quel que soit le chemin.
- `backend.service.name` / `port.number: 80` : référence le port **du
  Service**, pas le port du conteneur. Le contrôleur résout ensuite le Service
  vers ses EndpointSlices, qui pointent vers `5678`. C'est pour cela qu'il ne
  faut pas mettre `5678` dans l'Ingress.
- `ingressClassName: nginx` : optionnel si le contrôleur surveille aussi les
  Ingress sans classe, mais explicite la cible et évite toute ambiguïté si
  plusieurs contrôleurs sont installés.

Aucune modification des Services ou des Deployments n'est nécessaire : tout le
routage se fait au niveau du contrôleur.

## Vérification

```bash
kubectl -n cka-n04 describe ingress apps

node_ip=$(cat nodeip.txt)
node_port=$(cat nodeport.txt)

kubectl -n cka-n04 exec client -- \
  curl -fsS -H 'Host: apps.example.com' "http://${node_ip}:${node_port}/a"
kubectl -n cka-n04 exec client -- \
  curl -fsS -H 'Host: apps.example.com' "http://${node_ip}:${node_port}/b"
```

Attendu : `app-a` pour `/a` et `app-b` pour `/b`. `describe ingress` doit
montrer la règle `apps.example.com`, les deux chemins `Prefix` et les Services
`app-a`/`app-b` avec leurs EndpointSlices.

Pour vérifier le rôle de l'en-tête, comparer avec :

```bash
kubectl -n cka-n04 exec client -- \
  curl -sS -o /dev/null -w '%{http_code}\n' "http://${node_ip}:${node_port}/a"
```

Sans `Host`, le contrôleur renvoie `404` : la requête ne correspond à aucune
règle.

## Pourquoi c'est réaliste

- Exposer plusieurs applications derrière un seul point d'entrée HTTP, avec
  routage par nom d'hôte et par chemin, est le cas d'usage le plus courant
  d'un Ingress.
- Le symptôme « le contrôleur répond mais renvoie 404 » est typique d'un
  Ingress absent, d'un host mal orthographié ou d'un backend qui ne correspond
  pas à un Service existant.
- La confusion entre port du Service (80) et port du conteneur (5678) est une
  erreur fréquente : l'Ingress ne connaît que les Services et leurs
  EndpointSlices.
- En production, on utiliserait un nom DNS réel et un LoadBalancer devant le
  contrôleur plutôt qu'un NodePort, mais le mécanisme de routage interne reste
  identique.
