# Solution — Service reachability

> À lire après avoir tenté l'exercice.

## Symptôme

Le Pod `client` ne joint pas `http://web.cka-t05.svc.cluster.local/`. Les Pods
`web` sont pourtant `Running` et `Ready`.

## Diagnostic

### 1. Le Service existe-t-il et a-t-il des endpoints ?

```bash
kubectl -n cka-t05 get service web -o wide
kubectl -n cka-t05 get endpointslices -l kubernetes.io/service-name=web
kubectl -n cka-t05 describe service web
```

`Endpoints: <none>` et un EndpointSlice vide indiquent que le Service ne
sélectionne aucun Pod.

### 2. Comparer le sélecteur du Service aux labels des Pods

```bash
kubectl -n cka-t05 get service web -o jsonpath='{.spec.selector}'; echo
kubectl -n cka-t05 get pods --show-labels
```

Le Service sélectionne `app=web-frontend`, alors que les Pods portent
`app=web`. C'est la **première panne** : le sélecteur ne correspond à aucun Pod,
donc l'EndpointSlice reste vide et kube-proxy n'installe aucune règle vers les
Pods.

### 3. Vérifier le port une fois les endpoints présents

Après avoir corrigé le sélecteur, le Service publie bien deux adresses, mais la
connexion échoue encore. Comparer :

```bash
kubectl -n cka-t05 get service web -o jsonpath='{.spec.ports[0]}'; echo
kubectl -n cka-t05 get deployment web \
  -o jsonpath='{.spec.template.spec.containers[0].ports[0]}'; echo
```

Le Service utilise `targetPort: 8080` alors que nginx écoute sur le port 80
(`containerPort: 80`). C'est la **seconde panne** : le trafic est dirigé vers un
port fermé sur le Pod.

## Correction

Corriger le Service uniquement (le Deployment et ses Pods sont sains) :

```bash
kubectl -n cka-t05 patch service web --type=merge -p '
spec:
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
'
```

Ou en éditant l'objet :

```bash
kubectl -n cka-t05 edit service web
```

Résultat attendu :

```yaml
spec:
  type: ClusterIP
  selector:
    app: web
  ports:
    - name: http
      port: 80
      targetPort: 80
```

Le `clusterIP` ne doit pas changer : il est enregistré dans `clusterip.txt` au
moment du `setup.sh` et le validateur le vérifie.

## Vérification

```bash
kubectl -n cka-t05 get endpointslices -l kubernetes.io/service-name=web
kubectl -n cka-t05 exec client -- \
  curl -fsS http://web.cka-t05.svc.cluster.local/
```

La commande `curl` doit renvoyer la page d'accueil nginx (HTTP 200). Dans le
validateur, les deux Pods doivent apparaître comme endpoints *ready*.

## Pourquoi c'est réaliste

- Un changement de label sur le Deployment (ou une faute de frappe dans le
  sélecteur du Service) casse silencieusement les endpoints : le Service reste
  `ClusterIP` valide, mais `Endpoints: <none>`.
- Un `targetPort` erroné produit exactement le même symptôme côté utilisateur
  (timeout / connexion refusée) même avec des endpoints corrects. Il faut donc
  vérifier **sélecteur** puis **targetPort**.
- `kubectl get endpoints` est déprécié ; les EndpointSlices sont la source de
  vérité dans les versions récentes, et c'est ce que consulte le validateur.
- Modifier les labels des Pods pour correspondre au sélecteur du Service
  « réparerait » les endpoints, mais casserait le Deployment et d'autres
  consommateurs ; c'est interdit par l'énoncé et le validateur vérifie que le
  Deployment n'a pas bougé.
