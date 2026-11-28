# Solution — Network and delivery

> À lire après avoir tenté le mini-examen.

## Tâche 1 — Ingress (20 points)

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: apps
  namespace: cka-me02-ingress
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

```bash
kubectl apply -f ingress.yaml
NODEPORT=$(cat nodeport.txt); NODEIP=$(cat nodeip.txt)
kubectl -n cka-me02-ingress exec client -- \
  curl -fsS -H 'Host: apps.example.com' "http://$NODEIP:$NODEPORT/a"
kubectl -n cka-me02-ingress exec client -- \
  curl -fsS -H 'Host: apps.example.com' "http://$NODEIP:$NODEPORT/b"
```

Le `Host` est indispensable : sans lui, le contrôleur ne sait pas quelle règle
appliquer. Les Services sont déjà à `app-a`/`app-b` ; ne pas les modifier.

## Tâche 2 — NetworkPolicy (25 points)

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow
  namespace: cka-me02-netpol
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
              role: client
      ports:
        - protocol: TCP
          port: 5678
```

```bash
kubectl apply -f api-allow.yaml
kubectl -n cka-me02-netpol exec allowed -- \
  wget -qO- http://api.cka-me02-netpol.svc.cluster.local/
kubectl -n cka-me02-netpol exec denied -- \
  wget -qO- -T 3 http://api.cka-me02-netpol.svc.cluster.local/   # timeout
```

Le port de la NetworkPolicy est le port du **conteneur** (`5678`), pas le port
du Service (`80`). `default-deny` doit rester en place.

## Tâche 3 — Gateway API (20 points)

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: split
  namespace: cka-me02-gw
spec:
  parentRefs:
    - name: edge
      sectionName: http
  hostnames:
    - app.example.com
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /canary
      backendRefs:
        - name: canary
          port: 80
          weight: 100
    - matches:
        - path:
            type: PathPrefix
            value: /
      backendRefs:
        - name: stable
          port: 80
          weight: 90
        - name: canary
          port: 80
          weight: 10
```

```bash
kubectl apply -f httproute.yaml
kubectl -n cka-me02-gw get httproute split -o yaml
```

Sans contrôleur Gateway, aucune donnée n'est programmée : le validateur
contrôle le spec (parentRefs, hostnames, matches, poids). Un vrai contrôleur
programmerait le même objet.

## Tâche 4 — Helm (15 points)

```bash
helm install storefront chart -n cka-me02-helm --set replicaCount=2
helm upgrade storefront chart -n cka-me02-helm --set replicaCount=3
helm rollback storefront 1 -n cka-me02-helm
helm -n cka-me02-helm history storefront
helm -n cka-me02-helm get values storefront
kubectl -n cka-me02-helm get deploy storefront
```

Le rollback crée une **révision 3** avec les valeurs de la révision 1
(`replicaCount=2`). Le chart ne doit pas être modifié pour coder les réplicas
en dur.

## Tâche 5 — RBAC (20 points)

```bash
kubectl -n cka-me02-rbac create role cm-reader \
  --verb=get,list --resource=configmaps
kubectl -n cka-me02-rbac create rolebinding metrics-binding \
  --role=cm-reader --serviceaccount=cka-me02-rbac:metrics-reader
kubectl auth can-i get configmaps \
  --as=system:serviceaccount:cka-me02-rbac:metrics-reader -n cka-me02-rbac
kubectl auth can-i get secrets \
  --as=system:serviceaccount:cka-me02-rbac:metrics-reader -n cka-me02-rbac
```

Attendu : `yes` pour les ConfigMaps, `no` pour les Secrets. Un RoleBinding
suffit car le Role est namespaced ; ne pas utiliser un ClusterRole.

## Barème

```bash
bash validate.sh
```

Le script imprime `Score: N/100` ; il faut 100/100 pour réussir.
