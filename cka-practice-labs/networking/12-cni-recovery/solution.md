# Solution — CNI recovery

> À lire après avoir tenté l'exercice.

## Symptôme

Les Pods `probe` restent en `ContainerCreating`/`Pending` : ils n'obtiennent
pas d'adresse IP et ne peuvent pas démarrer. Le cluster et l'API répondent,
mais le réseau des Pods est absent. Les DaemonSets `cilium` et `cilium-envoy`
ainsi que la ConfigMap `cilium-config` ont été supprimés ; il ne reste que
l'opérateur Cilium et les CRDs.

## Diagnostic

```bash
kubectl get nodes
kubectl -n cka-n12 get pods -o wide
kubectl -n kube-system get ds
kubectl -n kube-system get pods -l k8s-app=cilium
kubectl -n kube-system get cm cilium-config
cilium status
```

- Les nœuds restent `Ready` (le kubelet fonctionne), mais les nouveaux Pods
  n'ont pas d'IP : c'est l'IPAM du CNI qui manque.
- Le DaemonSet `cilium` n'existe plus : aucun agent ne programme le réseau
  eBPF sur les nœuds.
- Les Pods déjà créés avant l'incident gardent leur réseau ; les nouveaux
  échouent, ce qui est typique d'un CNI absent.

## Correction

Le chart et l'opérateur Cilium sont toujours installés. `cilium install`
échoue avec `release name check failed: cannot reuse a name that is still in
use` ; il faut utiliser `cilium upgrade`, ou `cilium install` uniquement après
avoir supprimé complètement le release.

```bash
cilium upgrade --set ipam.mode=kubernetes
```

Les agents ont besoin de démarrer sur des nœuds qui peuvent encore être
`NotReady` pendant l'amorçage du CNI. Ajouter une tolérance large aux
DaemonSets Cilium :

```bash
for ds in cilium cilium-envoy; do
  kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1 && \
    kubectl -n kube-system patch daemonset "$ds" --type=merge \
      -p '{"spec":{"template":{"spec":{"tolerations":[{"operator":"Exists"}]}}}}'
done
```

Attendre que les agents soient prêts :

```bash
kubectl -n kube-system rollout status daemonset/cilium --timeout=300s
kubectl -n cka-n12 rollout status deployment/probe --timeout=300s
```

## Vérification

```bash
kubectl -n kube-system get ds cilium
kubectl -n cka-n12 get pods -o wide
kubectl -n cka-n12 exec deploy/probe -- \
  nslookup kubernetes.default.svc.cluster.local
```

Le DaemonSet doit être `3/3`, les deux Pods `probe` doivent avoir une IP et
être `Running`, et le DNS cluster doit répondre. Le validateur vérifie aussi
que les deux Pods sont sur des nœuds différents et se joignent.

## Pourquoi c'est réaliste

- **Un CNI n'est pas qu'un DaemonSet** : Cilium combine un agent par nœud, un
  opérateur, des CRDs et une ConfigMap. Supprimer les agents et la configuration
  casse l'IPAM et la programmation réseau sans arrêter l'API server.
- **Les Pods existants survivent** : leurs interfaces et leurs règles sont
  déjà en place ; seulement les nouveaux Pods échouent. C'est un piège classique
  en production (le cluster « semble » fonctionner).
- **`cilium install` n'est pas idempotent** quand le release existe encore :
  `cilium upgrade` est la commande correcte pour réappliquer le chart.
- **Tolérance d'amorçage** : pendant que les nœuds sont `NotReady`, les agents
  Cilium doivent pouvoir se programmer malgré les taints, sinon le CNI ne
  démarre jamais (œuf et poule).
