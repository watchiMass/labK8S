# Solution — Worker node recovery

> À lire après avoir tenté l'exercice.

## Symptôme

Le worker enregistré dans `node.txt` n'est plus `Ready`. La condition `Ready`
du nœud est `False` (ou `Unknown`) et le Pod `probe` du namespace `cka-t01`,
pourtant épinglé à ce worker, reste `Pending`. Les autres nœuds et le plan de
contrôle fonctionnent : l'API Kubernetes répond normalement.

## Diagnostic

### 1. Identifier le nœud affecté

```bash
NODE=$(cat node.txt)
kubectl get nodes -o wide
kubectl describe node "$NODE"
```

La sortie de `describe node` doit être lue en priorité :

- section `Conditions` : `Ready False`, avec par exemple
  `KubeletNotReady` ou `NodeStatusUnknown` ;
- section `Taints` : le contrôleur de nœud ajoute
  `node.kubernetes.io/not-ready:NoSchedule` tant que le nœud n'est pas sain,
  ce qui empêche la planification de nouveaux Pods.

### 2. Inspecter le service kubelet sur le worker

```bash
ssh "$NODE" 'systemctl status kubelet --no-pager'
ssh "$NODE" 'systemctl is-active kubelet; systemctl is-enabled kubelet'
ssh "$NODE" 'sudo journalctl -u kubelet --no-pager -n 80'
```

On observe :

- `Active: inactive (dead)` : le service kubelet est arrêté ;
- `is-enabled` renvoie `disabled` : le service ne démarrera pas au prochain
  boot ;
- le journal s'arrête à l'arrêt du service, sans erreur de certificat, de
  configuration ni de connexion à l'API.

La cause est donc un **service kubelet arrêté et désactivé**, pas un problème
d'identité du nœud (certificats, kubeconfig, CNI), ni un problème réseau.

### 3. Comprendre l'enchaînement

1. kubelet arrêté : le nœud ne publie plus son statut auprès de l'API.
2. Après le délai de grâce du contrôleur de nœud, la condition `Ready` passe à
   `False` et le taint `node.kubernetes.io/not-ready:NoSchedule` est ajouté.
3. Le scheduler ne place plus le Pod `probe` sur ce nœud, et le Pod reste
   `Pending`.
4. `disabled` garantit que le problème réapparaîtrait à chaque redémarrage du
   worker, même après un `restart` manuel.

## Correction

Il suffit de réactiver et démarrer l'unité sur le worker :

```bash
NODE=$(cat node.txt)
ssh "$NODE" 'sudo systemctl enable --now kubelet'
```

- `enable` crée le lien de démarrage automatique (persistant après reboot) ;
- `--now` démarre immédiatement le service.

Contrôle immédiat :

```bash
ssh "$NODE" 'systemctl is-active kubelet; systemctl is-enabled kubelet'
```

Les deux commandes doivent respectivement renvoyer `active` et `enabled`.

### Pourquoi ne pas faire `kubeadm reset` puis `kubeadm join` ?

Le nœud a conservé toute son identité : certificats dans
`/etc/kubernetes/pki`, `kubelet.conf`, configuration CNI et état local. Un
`kubeadm reset` supprimerait ces éléments et imposerait un nouveau join, avec
un risque de perte de configuration et d'interruption inutile. Le problème est
strictement un problème de cycle de vie du service.

### Pourquoi `enable` est-il indispensable ?

Un simple `systemctl start kubelet` remettrait le nœud `Ready` maintenant,
mais l'unité resterait `disabled` : elle ne démarrerait pas après un reboot du
worker. L'énoncé exige explicitement un service `enabled` au boot.

## Vérification

```bash
NODE=$(cat node.txt)

# Le nœud redevient Ready (peut prendre quelques dizaines de secondes)
kubectl get node "$NODE" -w

# Le Pod épinglé est planifié puis démarré sur ce worker
kubectl -n cka-t01 get pod probe -o wide

# Contrôle final
bash validate.sh
```

Résultat attendu :

- `kubelet` : `active` et `enabled` ;
- condition `Ready` du nœud : `True` ;
- Pod `probe` : phase `Running`, `.spec.nodeName` égal au nœud de `node.txt`.

Le taint `node.kubernetes.io/not-ready` disparaît automatiquement dès que le
nœud redevient sain, ce qui permet au scheduler de placer le Pod en attente.

## Pourquoi c'est réaliste

- Lors d'une maintenance, un opérateur peut arrêter le kubelet pour inspecter
  un nœud et oublier de le réactiver ; un `disable` accidentel lors d'un script
  d'installation est également courant.
- Le symptôme est trompeur : les Pods déjà présents peuvent rester visibles
  (statut figé) alors que le nœud ne reçoit plus rien, et toute nouvelle
  planification échoue silencieusement côté utilisateur.
- La distinction entre `start` (immédiat) et `enable` (persistant) est un point
  classique d'examen et de production.
