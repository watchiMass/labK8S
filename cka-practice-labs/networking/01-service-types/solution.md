# Solution — Types de Service

> À lire après avoir tenté l'exercice.

## Symptôme

Le scénario ne contient aucun Service. Depuis le Pod `client` :

```bash
kubectl -n cka-n01 exec client -- curl -sS --max-time 5 \
  http://web-cluster.cka-n01.svc.cluster.local/
```

échoue avec une erreur de résolution DNS (`Could not resolve host`), et
`http://<node-ip>:30080/` est refusé. Depuis `dns-client`,
`nslookup web-headless.cka-n01.svc.cluster.local` renvoie `NXDOMAIN`. Les deux
Pods `web` sont pourtant `Running` et `Ready`.

## Diagnostic

### 1. État des Services et des Pods

```bash
kubectl -n cka-n01 get services
kubectl -n cka-n01 get pods --show-labels -o wide
```

`kubectl get services` ne retourne aucun objet. Les deux Pods `web` portent
bien le label `app=web` et ont chacun une adresse IP de Pod distincte.

### 2. Vérifier que la résolution est bien liée au Service

```bash
kubectl -n cka-n01 exec client -- cat /etc/resolv.conf
kubectl -n cka-n01 exec dns-client -- nslookup kubernetes.default.svc.cluster.local
```

Le Pod utilise CoreDNS (`kube-dns.kube-system.svc.cluster.local`) et les noms
qui existent déjà se résolvent : le problème n'est pas le DNS du cluster, mais
l'absence des enregistrements correspondant aux Services à créer.

### 3. Comprendre ce qu'un Service publie

Un Service avec sélecteur ne crée pas de Pod : il demande au contrôleur
d'endpoints de remplir un **EndpointSlice** avec les adresses des Pods qui
correspondent au sélecteur. C'est ce slice que kube-proxy transforme en règles
de forwarding. Sans Service, il n'y a ni IP virtuelle, ni règle, ni nom DNS.

## Correction

Créer les trois Services avec le même sélecteur `app: web`. Chaque Service a
son propre rôle.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web-cluster
  namespace: cka-n01
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: web-node
  namespace: cka-n01
spec:
  type: NodePort
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
      nodePort: 30080
---
apiVersion: v1
kind: Service
metadata:
  name: web-headless
  namespace: cka-n01
spec:
  type: ClusterIP
  clusterIP: None
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
```

Appliquer :

```bash
kubectl apply -f services.yaml
```

Ou directement :

```bash
kubectl -n cka-n01 create service clusterip web-cluster --tcp=80:80 \
  --dry-run=client -o yaml | kubectl apply -f -
```

puis adapter `web-node` et `web-headless` (le plus simple reste le manifeste
ci-dessus).

### Ce que fait chaque type

- **ClusterIP** (`web-cluster`) : kube-proxy attribue une IP virtuelle stable
  dans la plage des Services. `web-cluster.cka-n01.svc.cluster.local` résout
  vers cette IP unique ; le trafic est réparti entre les deux Pods. C'est le
  type par défaut et le seul utilisable pour du trafic interne au cluster.
- **NodePort** (`web-node`) : reprend le comportement ClusterIP et ouvre en
  plus le port `30080` sur **chaque** nœud. Le Service reste joignable par son
  IP de cluster ; le NodePort sert aux clients extérieurs au cluster. La plage
  par défaut est `30000-32767` et le port doit être libre.
- **Headless** (`web-headless`) : `clusterIP: None` supprime l'IP virtuelle et
  le load-balancing de kube-proxy. Le DNS renvoie un enregistrement A par Pod
  prêt, et non une IP de Service. Le client choisit lui-même l'adresse, ce qui
  est utile pour les bases de données, les StatefulSets ou tout protocole qui
  a besoin de connaître les instances individuelles.

Dans les trois cas, le contrôleur d'endpoints surveille le sélecteur et met à
jour les EndpointSlices dès qu'un Pod devient prêt ou disparaît. Les
EndpointsSlices portent le label `kubernetes.io/service-name=<nom>`.

### DNS

CoreDNS crée les enregistrements à partir des Services :

- Service ClusterIP : `web-cluster.cka-n01.svc.cluster.local` → A = ClusterIP ;
- Service headless : `web-headless.cka-n01.svc.cluster.local` → une réponse A
  contenant **les adresses IP des Pods prêts**.

C'est pour cela que `nslookup` sur le Service headless doit afficher les deux
adresses des Pods `web`, et que `curl` sur le Service ClusterIP doit renvoyer
la page nginx.

## Vérification

```bash
kubectl -n cka-n01 get services
kubectl -n cka-n01 get endpointslices \
  -l 'kubernetes.io/service-name in (web-cluster,web-node,web-headless)'

kubectl -n cka-n01 exec client -- \
  curl -fsS -o /dev/null -w '%{http_code}\n' \
  http://web-cluster.cka-n01.svc.cluster.local/

node_ip=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
kubectl -n cka-n01 exec client -- \
  curl -fsS -o /dev/null -w '%{http_code}\n' "http://${node_ip}:30080/"

kubectl -n cka-n01 exec dns-client -- \
  nslookup web-headless.cka-n01.svc.cluster.local
```

Attendu :

- trois Services présents, `web-headless` avec `CLUSTER-IP: None` ;
- chaque EndpointSlice contient les deux adresses des Pods ;
- `200` pour le ClusterIP et pour le NodePort ;
- `nslookup` affiche les deux adresses IP des Pods.

## Pourquoi c'est réaliste

- Choisir entre ClusterIP, NodePort et headless est une décision d'architecture
  courante : accès interne, exposition temporaire sur un nœud, ou découverte
  directe des instances.
- Un NodePort mal choisi (déjà occupé ou hors plage) est refusé par l'API ; un
  Service headless mal compris (on s'attend à une IP unique) produit des
  comportements surprenants côté client.
- Les EndpointSlices sont la source de vérité moderne pour le routage ; les
  anciens objets `Endpoints` sont dépréciés.
- Le DNS headless est la base de la découverte de pairs pour les bases de
  données et les applications à état.
