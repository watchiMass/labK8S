# Solution — Name resolution

> À lire après avoir tenté l'exercice.

## Symptôme

Les Pods ne résolvent plus les noms de Service du cluster. Depuis `client` :

```bash
kubectl -n cka-t08 exec client -- nslookup web.cka-t08.svc.cluster.local
```

renvoie une erreur (`server can't find ...: NXDOMAIN`, `SERVFAIL` ou un
timeout), alors que les Pods `web` sont `Running` et `Ready` et que le Service
possède des endpoints.

## Diagnostic

### 1. Vérifier CoreDNS

```bash
kubectl -n kube-system get pods -l k8s-app=kube-dns
kubectl -n kube-system logs -l k8s-app=kube-dns --tail=50
```

Les Pods CoreDNS tournent et sont `Ready`. Les logs ne montrent pas d'erreur de
plugin, mais les requêtes pour `cluster.local` sont transmises à l'amont au lieu
d'être traitées localement.

### 2. Inspecter la configuration (Corefile)

```bash
kubectl -n kube-system get configmap coredns -o yaml
```

Le bloc `kubernetes` a disparu du Corefile. Un Corefile sain contient :

```
kubernetes cluster.local in-addr.arpa ip6.arpa {
   pods insecure
   fallthrough in-addr.arpa ip6.arpa
   ttl 30
}
```

Sans ce plugin, CoreDNS ne connaît plus la zone `cluster.local` : les requêtes
`*.svc.cluster.local` partent vers le résolveur amont du nœud, qui ne connaît
pas ces noms, d'où `NXDOMAIN`/timeout. Les noms externes continuent de
fonctionner, car `forward . /etc/resolv.conf` est toujours présent.

### 3. Comprendre l'ordre des plugins

Dans le bloc serveur `.:53 { ... }`, l'ordre est significatif : `kubernetes`
doit être présent avant `forward`. Le plugin `kubernetes` répond pour la zone
`cluster.local` (et les zones inverses), et `fallthrough` laisse passer les
autres noms vers la suite de la chaîne (puis `forward`).

## Correction

Restaurer le bloc dans le ConfigMap `coredns`, puis recharger CoreDNS.

```bash
kubectl -n kube-system edit configmap coredns
```

Réinsérer le bloc `kubernetes ... { ... }` dans le bloc `.:53`, par exemple
juste après `ready` :

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: coredns
  namespace: kube-system
data:
  Corefile: |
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
        prometheus :9153
        forward . /etc/resolv.conf
        cache 30
        loop
        reload
        loadbalance
    }
```

Forcer la prise en compte (le plugin `reload` recharge le Corefile, mais un
redémarrage immédiat est plus simple) :

```bash
kubectl -n kube-system rollout restart deployment/coredns
kubectl -n kube-system rollout status deployment/coredns
```

## Vérification

```bash
kubectl -n cka-t08 exec client -- nslookup web.cka-t08.svc.cluster.local
kubectl -n cka-t08 exec client -- nslookup kubernetes.default.svc.cluster.local
```

La première commande doit afficher l'adresse `ClusterIP` du Service `web`
(`kubectl -n cka-t08 get svc web`), la seconde l'adresse du Service
`kubernetes` (généralement `10.96.0.1`).

## Pourquoi c'est réaliste

- CoreDNS est le DNS du cluster ; sa configuration est un simple ConfigMap.
  Une édition malheureuse (ou un patch automatisé) qui supprime le bloc
  `kubernetes` casse la résolution de tous les Services, sans toucher aux
  workloads ni au réseau.
- Le symptôme est identique à un problème de NetworkPolicy DNS ou de
  kube-proxy, d'où l'intérêt de commencer par les logs CoreDNS et le Corefile.
- Le bloc `kubernetes` ne gère que la zone du cluster. Les noms externes passent
  par `forward`, ce qui explique qu'Internet continue de fonctionner.
