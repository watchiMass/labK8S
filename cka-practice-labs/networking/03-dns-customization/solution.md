# Solution — Personnalisation du DNS de cluster

> À lire après avoir tenté l'exercice.

## Symptôme

Depuis le Pod `client` :

```bash
kubectl -n cka-n03 exec client -- nslookup api.internal.
```

renvoie `NXDOMAIN` (ou `can't resolve`), alors que les noms Kubernetes
habituels fonctionnent :

```bash
kubectl -n cka-n03 exec client -- \
  nslookup kubernetes.default.svc.cluster.local
```

Le Service `backend` existe et répond en interne, mais aucun nom DNS
`api.internal.` ne lui est associé.

## Diagnostic

### 1. Vérifier que le problème est bien côté DNS

```bash
kubectl -n cka-n03 get deployment,service,endpointslices
kubectl -n cka-n03 exec client -- cat /etc/resolv.conf
```

Le Pod `client` utilise CoreDNS comme serveur DNS :

```text
nameserver 10.96.0.10
search cka-n03.svc.cluster.local svc.cluster.local cluster.local
options ndots:5
```

`backend` a bien des endpoints. Le nom `api.internal.` n'existe simplement dans
aucune zone connue de CoreDNS.

### 2. Inspecter la configuration CoreDNS

```bash
kubectl -n kube-system get configmap coredns -o yaml
kubectl -n kube-system get pods -l k8s-app=kube-dns
```

Le Corefile ne contient qu'un bloc serveur `.:53` avec les plugins standards
(`kubernetes`, `forward`, `cache`, etc.). Aucune règle ne traite
`api.internal.`, donc la requête atteint `forward` et part vers le résolveur
du nœud, qui ne connaît pas ce nom privé.

### 3. Comprendre le point clé : le point final

Le nom demandé est `api.internal.` **avec un point final**, c'est-à-dire un nom
absolu (FQDN). Sans ce point, le résolveur du Pod applique la liste `search` et
`ndots:5` : `api.internal` (2 points, moins que `ndots:5`) serait d'abord
essayé comme `api.internal.cka-n03.svc.cluster.local`, puis
`api.internal.svc.cluster.local`, etc. C'est pour cela que l'énoncé impose le
point final : la requête arrive telle quelle à CoreDNS sous la forme
`api.internal.`.

## Correction

Ajouter une règle `rewrite` dans le bloc serveur `.:53` du Corefile :

```text
.:53 {
    errors
    health {
        lameduck 5s
    }
    ready
    kubernetes cluster.local in-addr.arpa ip6.arpa {
        pods insecure
        fallthrough in-addr.arpa ip6.arpa
        ttl 30
    }
    rewrite name exact api.internal. backend.cka-n03.svc.cluster.local.
    prometheus :9153
    forward . /etc/resolv.conf
    cache 30
    loop
    reload
    loadbalance
}
```

La ligne essentielle est :

```text
rewrite name exact api.internal. backend.cka-n03.svc.cluster.local.
```

Détail de la syntaxe :

- `rewrite` est le plugin de réécriture de requêtes ;
- `name` indique que l'on réécrit le nom de la question ;
- `exact` impose une correspondance stricte, sans expression régulière ni
  suffixe. `api.internal.` (avec le point) ne correspond qu'à ce FQDN exact ;
- la cible `backend.cka-n03.svc.cluster.local.` est un FQDN absolu (point
  final) que le plugin `kubernetes` sait résoudre vers la ClusterIP du Service
  `backend` ;
- le point final des deux côtés est indispensable : sans lui, la règle ne
  correspondrait pas au nom absolu reçu, ou la cible serait interprétée comme
  un nom relatif.

L'ordre textuel des plugins dans le bloc n'est pas l'ordre d'exécution :
CoreDNS suit l'ordre de son `plugin.cfg`. `rewrite` y est exécuté avant
`kubernetes`, donc la requête est réécrite puis résolue par la zone du
cluster. Par défaut, le plugin réécrit aussi le nom dans la réponse, si bien
que le client voit toujours `api.internal.` avec l'IP du Service.

### Appliquer

```bash
kubectl -n kube-system edit configmap coredns
```

Ajouter la ligne, enregistrer, puis recharger CoreDNS :

```bash
kubectl -n kube-system rollout restart deployment/coredns
kubectl -n kube-system rollout status deployment/coredns --timeout=120s
```

Le plugin `reload` surveille le fichier monté et recharge la configuration,
mais un redémarrage explicite garantit que tous les Pods ont la nouvelle
version et évite les états transitoires.

### Alternatives

- Plugin `hosts` :

  ```text
  hosts {
      10.96.123.45 api.internal
      fallthrough
  }
  ```

  Cela fonctionne mais **fige l'IP** : si la ClusterIP de `backend` change (le
  Service est recréé), le nom pointe vers une adresse morte. La règle
  `rewrite` reste dynamique.

- Plugin `template` : répond directement avec une valeur A, mais il faut là
  aussi connaître l'IP à l'avance.

La solution `rewrite` est préférée car elle délègue la résolution au plugin
`kubernetes` et suit automatiquement la ClusterIP du Service.

## Vérification

```bash
kubectl -n cka-n03 get service backend -o jsonpath='{.spec.clusterIP}'; echo

kubectl -n cka-n03 exec client -- nslookup api.internal.
kubectl -n cka-n03 exec client -- \
  nslookup kubernetes.default.svc.cluster.local

kubectl -n kube-system get deployment coredns
```

Attendu :

- `nslookup api.internal.` affiche `Address: <ClusterIP de backend>` ;
- les noms Kubernetes existants continuent de se résoudre ;
- CoreDNS est `Ready` (toutes les répliques).

## Pourquoi c'est réaliste

- Les entreprises veulent souvent un nom interne stable (`api.internal`,
  `db.corp`, etc.) qui ne dépende pas du namespace ou du nom du Service
  Kubernetes, et qui soit identique dans tous les environnements.
- CoreDNS est le point d'entrée DNS de tous les Pods : une règle dans le
  ConfigMap s'applique au cluster entier, sans toucher aux applications.
- Le piège du point final et de `ndots` est très courant : une règle
  `api.internal` sans point peut sembler correcte mais ne jamais correspondre
  aux requêtes réelles.
- Une erreur dans le Corefile peut casser tout le DNS du cluster ; il faut
  toujours vérifier `kubernetes.default.svc.cluster.local` après modification
  et savoir revenir à la sauvegarde (`coredns-corefile.orig`).
