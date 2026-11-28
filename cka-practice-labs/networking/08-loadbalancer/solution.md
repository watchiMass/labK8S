# Solution — Load balancer

> À lire après avoir tenté l'exercice.

## Symptôme

MetalLB est bien présent, mais un Service de type `LoadBalancer` reste avec
`EXTERNAL-IP: <pending>` : aucun pool d'adresses n'est configuré et aucune
annonce L2 n'est publiée. Les Pods `web` sont pourtant `Running` et `Ready`.

## Diagnostic

### 1. Vérifier MetalLB

```bash
kubectl -n metallb-system get pods
kubectl -n metallb-system get deployment,daemonset
```

Le `controller` et les `speaker` (un par nœud) doivent être `Running`. Le
contrôleur attribue les adresses aux Services `LoadBalancer`, les speakers les
annoncent sur le réseau.

### 2. Vérifier la configuration d'adressage

```bash
kubectl -n metallb-system get ipaddresspool
kubectl -n metallb-system get l2advertisement
kubectl -n metallb-system get ipaddresspool lab-pool -o yaml
```

Aucun pool ni aucune annonce n'existe : MetalLB n'a aucune adresse à
distribuer.

### 3. Vérifier le Service

```bash
kubectl -n cka-n08 get service web
kubectl -n cka-n08 get service web-lb -o yaml
kubectl -n cka-n08 get endpointslices -l kubernetes.io/service-name=web
```

Un Service `LoadBalancer` reste `pending` tant que son allocation échoue.
Vérifier aussi les logs du contrôleur :

```bash
kubectl -n metallb-system logs deployment/controller | tail -n 40
```

### 4. Vérifier le réseau

```bash
kubectl get nodes -o wide
curl -s http://192.168.56.200/ -o /dev/null -w '%{http_code}\n'
```

Le pool doit être dans le même réseau L2 que les nœuds (`192.168.56.0/24` dans
le lab Vagrant), sinon les réponses ARP des speakers n'atteindront pas les
clients.

## Correction

### 1. Pool et annonce L2

```yaml
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: lab-pool
  namespace: metallb-system
spec:
  addresses:
    - 192.168.56.200-192.168.56.210
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: lab-l2
  namespace: metallb-system
spec:
  ipAddressPools:
    - lab-pool
```

```bash
kubectl apply -f metallb-pool.yaml
kubectl -n metallb-system get ipaddresspool,l2advertisement
```

### 2. Service LoadBalancer

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web-lb
  namespace: cka-n08
spec:
  type: LoadBalancer
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
```

```bash
kubectl apply -f web-lb.yaml
```

Points clés :

- Le `speaker` élu pour une adresse répond aux requêtes ARP (IPv4) pour cette
  adresse sur son nœud. Le trafic arrive donc sur un nœud du cluster, puis
  kube-proxy le dirige vers un Pod de `web`.
- `L2Advertisement` doit référencer explicitement `lab-pool` dans
  `spec.ipAddressPools` ; sans cela, l'adresse est allouée mais jamais annoncée
  et le Service reste injoignable de l'extérieur.
- Le Service sélectionne `app=web` et cible le port conteneur 80, ce qui publie
  les deux Pods comme endpoints.
- Un Service `LoadBalancer` n'a pas de plan de données propre : il dépend d'un
  contrôleur externe (ici MetalLB) pour l'adresse et de kube-proxy/CNI pour
  l'acheminement.

## Vérification

```bash
# L'adresse doit être dans le pool
kubectl -n cka-n08 get service web-lb -o wide

# Deux endpoints prêts
kubectl -n cka-n08 get endpointslices -l kubernetes.io/service-name=web-lb

# La page nginx doit répondre depuis le nœud de contrôle
EXT_IP=$(kubectl -n cka-n08 get service web-lb \
  -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
curl -s -o /dev/null -w '%{http_code}\n' "http://$EXT_IP/"
```

Attendu : `EXTERNAL-IP` entre `192.168.56.200` et `192.168.56.210`, deux
endpoints, et un code HTTP `200`.

En cas d'échec, inspecter les logs du speaker élu :

```bash
kubectl -n metallb-system logs daemonset/speaker | tail -n 50
```

## Pourquoi c'est réaliste

- Sur un cluster bare-metal (kubeadm), il n'existe pas de load balancer
  fourni par le cloud : sans MetalLB, tout Service `LoadBalancer` reste
  `<pending>`. C'est un cas d'examen fréquent.
- La séparation pool / annonce est volontaire : un pool définit les adresses
  disponibles, l'annonce définit comment elles sont exposées (L2/ARP ou BGP).
- Une plage L2 doit être routable et libre ; un pool hors du réseau des nœuds
  produit un Service avec une adresse mais injoignable — un piège classique.
