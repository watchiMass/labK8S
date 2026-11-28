# Solution — Endpoints externes

> À lire après avoir tenté l'exercice.

## Symptôme

Le Service `external-api` n'existe pas dans `cka-n02`. Depuis le Pod
`client` :

```bash
kubectl -n cka-n02 exec client -- curl -sS --max-time 5 \
  http://external-api.cka-n02.svc.cluster.local/
```

échoue sur la résolution du nom. Le workload `mock-external`, lui, répond si on
le joint directement par l'IP de son Pod (celle notée dans `target-ip.txt`).

## Diagnostic

### 1. État des namespaces

```bash
kubectl -n cka-n02 get services,endpointslices
kubectl -n cka-n02-ext get pods -o wide
cat target-ip.txt
```

`cka-n02` ne contient aucun Service : ni ClusterIP, ni EndpointSlice. Le Pod de
`mock-external` est `Running` et son IP correspond à celle du fichier.

### 2. Pourquoi un Service classique ne peut pas le sélectionner

```bash
kubectl -n cka-n02-ext get pods --show-labels
```

Un sélecteur de Service ne cherche que des Pods **dans son propre namespace**.
Ici le workload cible est dans `cka-n02-ext`. Même avec un label identique, un
Service de `cka-n02` ne le verrait pas. Et si le workload était un serveur
externe (VM, base de données managée), il n'aurait de toute façon aucun label
Kubernetes.

### 3. Vérifier qu'aucun contrôleur ne va écraser la configuration

Un EndpointSlice n'est créé automatiquement par le contrôleur que pour un
Service **avec** sélecteur. Un Service sans sélecteur laisse le contrôleur
inactif : les slices que l'on écrit manuellement restent la source de vérité.
C'est la méthode officielle pour attacher une cible non-Kubernetes.

## Correction

### 1. Service sans sélecteur

```yaml
apiVersion: v1
kind: Service
metadata:
  name: external-api
  namespace: cka-n02
spec:
  type: ClusterIP
  ports:
    - name: http
      port: 80
      targetPort: 80
```

Aucun `selector` n'est déclaré. Kubernetes attribue quand même une ClusterIP et
un nom DNS ; il ne reste plus qu'à remplir les endpoints manuellement.

### 2. EndpointSlice manuel

Remplacer l'IP par celle de `target-ip.txt` :

```yaml
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: external-api-manual
  namespace: cka-n02
  labels:
    kubernetes.io/service-name: external-api
addressType: IPv4
ports:
  - name: http
    protocol: TCP
    port: 80
endpoints:
  - addresses:
      - 10.244.1.23
    conditions:
      ready: true
```

Appliquer :

```bash
target_ip=$(cat target-ip.txt)
sed "s/10.244.1.23/${target_ip}/" external-api.yaml | kubectl apply -f -
```

Ou éditer le YAML avant de l'appliquer. Les champs importants :

- `metadata.labels.kubernetes.io/service-name: external-api` : c'est ce label,
  et non le nom de l'objet, qui rattache le slice au Service. Il doit
  correspondre exactement au nom du Service.
- `addressType: IPv4` : la cible est une adresse IPv4 littérale. Les autres
  valeurs possibles sont `IPv6` et `FQDN` (pour un nom externe).
- `endpoints[].addresses` : liste d'adresses IP (ou de noms pour `FQDN`).
- `endpoints[].conditions.ready: true` : indique que la cible est prête et
  qu'elle doit être utilisée par kube-proxy.
- `ports[]` : le port sur lequel joindre la cible. Le `name` doit correspondre
  au nom du port du Service (`http` ici) pour que les deux soient associés.

### 3. Vérifier le résultat

```bash
kubectl -n cka-n02 get service external-api -o yaml
kubectl -n cka-n02 get endpointslices \
  -l kubernetes.io/service-name=external-api -o yaml
```

Le Service doit avoir un `spec.clusterIP` mais pas de `spec.selector`. Le slice
doit afficher l'IP cible et un port 80 prêt.

## Vérification

```bash
kubectl -n cka-n02 get endpointslices \
  -l kubernetes.io/service-name=external-api

kubectl -n cka-n02 exec client -- \
  curl -fsS -o /dev/null -w '%{http_code}\n' \
  http://external-api.cka-n02.svc.cluster.local/
```

Attendu : HTTP `200` et la page d'accueil nginx. kube-proxy a programmé une
règle vers l'adresse de l'EndpointSlice ; le trafic vers la ClusterIP est
redirigé vers l'IP externe sur le port 80.

## Pourquoi c'est réaliste

- C'est la façon standard d'exposer une base de données managée, une VM
  legacy, un service d'un autre cluster ou un serveur en cours de migration
  sous un nom DNS Kubernetes stable.
- Le Service sans sélecteur permet aussi de garder le même nom et la même
  ClusterIP pendant une migration : on bascule progressivement les adresses de
  l'EndpointSlice (par exemple vers un nouveau cluster) sans changer le code
  des applications.
- Les anciens objets `Endpoints` permettaient déjà cela, mais ils sont
  dépréciés au profit des EndpointSlices, qui gèrent mieux le multi-adresses,
  le multi-ports et l'IPv6.
- Point de vigilance : l'IP externe peut changer. Si la cible est un Pod,
  l'EndpointSlice devra être mis à jour à chaque redémarrage ; pour un serveur
  stable, on préférera `addressType: FQDN` avec un nom DNS.
