# Solution — Gateway route

> À lire après avoir tenté l'exercice.

## Symptôme

Le Gateway `edge` existe, les Services `stable` et `canary` répondent, mais
aucune route ne dirige le trafic vers eux : il n'existe aucun objet
`HTTPRoute`. Comme aucun contrôleur Gateway n'est installé, il n'y a de toute
façon pas de plan de données ; la correction consiste à exprimer la bonne
spécification d'acheminement.

## Diagnostic

### 1. Vérifier le Gateway et ses listeners

```bash
kubectl -n cka-n07 get gateway edge -o wide
kubectl -n cka-n07 get gateway edge -o yaml
```

Le Gateway `edge` utilise `gatewayClassName: example` et possède un listener
`http` sur le port 80. Le nom et la section du listener sont importants : une
`HTTPRoute` s'y attache via `parentRefs[].sectionName`.

### 2. Vérifier les routes existantes

```bash
kubectl -n cka-n07 get httproute
kubectl -n cka-n07 get httproute split -o yaml
```

`split` est absente. Sans route, le Gateway n'a aucune règle à appliquer.

### 3. Vérifier les Services backend

```bash
kubectl -n cka-n07 get service stable canary
kubectl -n cka-n07 get endpointslices -l kubernetes.io/service-name=stable
kubectl -n cka-n07 get endpointslices -l kubernetes.io/service-name=canary
```

Les deux Services existent et exposent le port 80 (cible 5678). Une `HTTPRoute`
référence toujours le **port du Service** dans `backendRefs[].port` (ici 80).

## Correction

Créer `HTTPRoute split` avec deux règles ordonnées : la règle la plus
spécifique (`/canary`) d'abord, puis la règle générale (`/`).

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: split
  namespace: cka-n07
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
kubectl apply -f split.yaml
```

Points clés :

- `parentRefs` attache la route au Gateway `edge`. Sans `sectionName: http`,
  la route viserait tous les listeners compatibles du Gateway ; ici on cible
  explicitement le listener HTTP.
- `hostnames` restreint la route à `app.example.com`. Une requête avec un autre
  en-tête `Host` ne serait pas prise en compte par cette route.
- `matches[].path.type: PathPrefix` fait correspondre tous les chemins
  commençant par la valeur, par exemple `/canary` et `/canary/v2`. C'est aussi
  le type par défaut.
- L'ordre des règles compte : la première règle qui correspond gagne. `/canary`
  doit donc précéder `/`, sinon la règle générale capturerait aussi le canary.
- `weight` est relatif : `90` et `10` donnent 90 % / 10 %. Un poids omis vaut
  `1` ; une seule référence à `100` (ou sans poids) envoie 100 % du trafic.
- Les `backendRefs[].port` référencent le port du Service (80), pas le port du
  conteneur (5678) : la traduction vers 5678 est faite par le Service.

## Vérification

```bash
kubectl -n cka-n07 get httproute split -o yaml

kubectl -n cka-n07 get httproute split \
  -o jsonpath='{range .spec.rules[*]}{.matches[0].path.value}{" -> "}{range .backendRefs[*]}{.name}{":"}{.weight}{" "}{end}{"\n"}{end}'
```

Résultat attendu :

```text
/canary -> canary:100
/ -> stable:90 canary:10
```

Contrôles complémentaires :

```bash
kubectl -n cka-n07 get httproute split \
  -o jsonpath='{.spec.parentRefs[0].name}:{.spec.parentRefs[0].sectionName}{"\n"}'
kubectl -n cka-n07 get httproute split -o jsonpath='{.spec.hostnames[*]}{"\n"}'
```

Sans contrôleur, `status.parents` peut rester vide et aucune adresse n'est
publiée sur le Gateway. C'est normal : le validateur inspecte la spécification
de la route, pas un plan de données inexistant.

## Pourquoi c'est réaliste

- La Gateway API sépare l'infrastructure (Gateway, gérée par l'équipe plateforme
  ou un contrôleur) des règles applicatives (HTTPRoute, gérées par l'équipe
  applicative). Savoir attacher une route à un listener précis avec
  `sectionName` est essentiel.
- L'ordre et la spécificité des correspondances de chemin sont une source
  classique de mauvais routage (un `/` placé avant `/canary` capture tout).
- Les poids `backendRefs` permettent un déploiement progressif (canary
  release) sans toucher aux Services.
