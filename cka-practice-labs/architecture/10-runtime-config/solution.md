# Solution — Worker runtime recovery

> À lire après avoir tenté l'exercice.

## Symptôme

Le nœud enregistré dans `node.txt` est `NotReady`. Les Pods qui lui sont
destinés, dont `probe` dans le namespace `cka-a10`, ne démarrent pas.

```bash
NODE="$(cat node.txt)"
kubectl get node "$NODE"
```

La colonne `STATUS` vaut `NotReady`. Tous les autres nœuds sont sains : il
s'agit d'un problème local au worker, pas d'une panne du control plane.

## Diagnostic

### 1. Confirmer l'état du nœud

```bash
kubectl describe node "$NODE" | sed -n '/Conditions/,/Addresses/p'
```

La condition `Ready` est `False` avec la raison `KubeletNotReady` :

```text
Type             Status  Reason            Message
----             ------  ------            -------
Ready            False   KubeletNotReady   container runtime not ready: ...
```

### 2. Regarder les services sur le worker

```bash
ssh "$NODE"
sudo systemctl status kubelet containerd --no-pager
sudo journalctl -u kubelet -n 200 --no-pager
sudo journalctl -u containerd -n 200 --no-pager
```

On observe que `containerd` tourne, mais que le kubelet échoue à joindre son
runtime :

```text
failed to get container runtime: ... dial unix /var/run/containerd/containerd.sock.broken:
connect: no such file or directory
```

Le kubelet cherche donc un socket CRI qui n'existe pas.

### 3. Inspecter les deux configurations

```bash
sudo grep -n 'containerRuntimeEndpoint' /var/lib/kubelet/config.yaml
sudo grep -n 'SystemdCgroup' /etc/containerd/config.toml
```

Résultat après l'injection de la panne :

```text
containerRuntimeEndpoint: unix:///var/run/containerd/containerd.sock.broken
...
SystemdCgroup = false
```

Deux réglages ont été cassés lors de la tentative de mise à jour du runtime :

1. **Endpoint CRI du kubelet** : le suffixe `.broken` pointe vers un socket
   inexistant. Le kubelet ne peut plus créer ni lister de conteneurs.
2. **Driver cgroup de containerd** : `SystemdCgroup = false` fait utiliser
   `cgroupfs` à containerd, alors que le kubelet est configuré pour `systemd`.
   Les deux composants doivent utiliser le même driver ; sinon la gestion des
   cgroups des Pods devient incohérente et le nœud ne reste pas stable.

Le socket réel de containerd est `/var/run/containerd/containerd.sock`
(éventuellement `/run/containerd/containerd.sock`, qui est le même chemin via
le lien symbolique `/var/run`).

## Correction

Deux approches équivalentes sont acceptables. Dans les deux cas, il faut
corriger **les deux** réglages, puis redémarrer containerd **avant** le kubelet.

### Option A — restaurer les sauvegardes fournies par le setup

`setup.sh` a déposé les fichiers d'origine dans le répertoire de l'exercice,
sur le control plane :

```bash
NODE="$(cat node.txt)"

ssh "$NODE" 'sudo tee /etc/containerd/config.toml >/dev/null' \
  < containerd-config.toml.orig
ssh "$NODE" 'sudo tee /var/lib/kubelet/config.yaml >/dev/null' \
  < kubelet-config.yaml.orig
```

### Option B — corriger les deux fichiers à la main

```bash
NODE="$(cat node.txt)"
ssh "$NODE"
```

Puis, sur le worker :

```bash
# 1. Retrouver le socket containerd d'origine dans le kubelet
sudo sed -i 's#containerd.sock.broken#containerd.sock#' /var/lib/kubelet/config.yaml

# 2. Remettre le driver cgroup systemd côté containerd
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
```

Vérifier le résultat :

```bash
sudo grep -n 'containerRuntimeEndpoint' /var/lib/kubelet/config.yaml
sudo grep -n 'SystemdCgroup' /etc/containerd/config.toml
```

### Redémarrer dans le bon ordre

```bash
sudo systemctl restart containerd
sudo systemctl restart kubelet
```

Containerd doit être opérationnel avant que le kubelet ne se reconnecte à lui.
Inutile de redémarrer les deux en même temps : le kubelet retenterait sa
connexion au socket pendant que containerd redémarre.

## Vérification

```bash
NODE="$(cat node.txt)"

kubectl get node "$NODE"
ssh "$NODE" 'systemctl is-active containerd kubelet'
kubectl -n cka-a10 get pod probe -o wide
kubectl -n cka-a10 get pod probe -o jsonpath='{.spec.nodeName}'; echo
```

Attendu :

- le nœud est `Ready` (`Ready=True`) ;
- `containerd` et `kubelet` répondent `active` ;
- `probe` est `Running` et son `.spec.nodeName` vaut la valeur de `node.txt` ;
- `containerd` utilise de nouveau `SystemdCgroup = true` et le kubelet pointe
  vers le socket containerd sans `.broken`.

Si le Pod `probe` était resté `Pending`, il est planifié dès que le nœud
redevient `Ready` ; aucun redéploiement n'est nécessaire.

## Pourquoi c'est réaliste

- **Mise à jour de runtime** : containerd et le kubelet sont deux composants
  distincts, avec leurs propres fichiers de configuration. Une mise à jour
  partielle peut laisser un socket CRI erroné ou un driver cgroup différent.
- **Endpoint CRI** : `containerRuntimeEndpoint` est l'adresse du socket CRI
  utilisée par le kubelet. Une faute de frappe (`.broken`, mauvais chemin,
  mauvais socket) empêche toute gestion de conteneurs, et le nœud passe
  `NotReady` même si containerd est actif.
- **Driver cgroup** : containerd et le kubelet doivent utiliser le même driver,
  en pratique `systemd` sur les distributions modernes. Un mélange
  `systemd`/`cgroupfs` provoque des erreurs de création de cgroups et des Pods
  instables, voire un nœud `NotReady`. C'est exactement pour cela que
  l'installation du lab configure `SystemdCgroup = true`.
- **Pas de reset/rejoin** : `kubeadm reset` supprimerait la configuration du
  nœud et ses certificats, puis imposerait un `kubeadm join`. Ici, seules deux
  valeurs de configuration sont fausses ; corriger les fichiers et redémarrer
  les services suffit, sans toucher à l'appartenance du nœud au cluster.
- **Ordre de redémarrage** : redémarrer containerd puis kubelet évite que le
  kubelet ne boucle sur un socket momentanément absent.
