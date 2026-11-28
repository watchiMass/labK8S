# Solution — Cluster upgrade

> À lire après avoir tenté l'exercice.

## Symptôme

Il n'y a pas d'incident : le cluster est sain en v1.36.x. L'objectif est une
montée de version planifiée vers v1.37.0. Le fichier `before.txt` contient la
version de départ ; il ne doit pas être confondu avec l'état final attendu.

```bash
cat before.txt          # par exemple v1.36.7
kubectl get nodes       # tous Ready
kubeadm version -o short
```

## Diagnostic

Avant de commencer, on vérifie l'état du cluster et des paquets :

```bash
kubectl get nodes -o wide
kubectl get pods -n kube-system
kubeadm version -o short
apt-cache policy kubeadm kubelet kubectl
```

Points importants :

- le dépôt Kubernetes est dans
  `/etc/apt/sources.list.d/kubernetes.list` et pointe encore sur `v1.36` ;
- les paquets `kubeadm`, `kubelet` et `kubectl` sont **holdés**
  (`apt-mark hold`), ce qui empêche `apt-get install` de les mettre à jour ;
- la version cible est fournie par le dépôt officiel v1.37 de `pkgs.k8s.io`.

## Correction

La montée de version se fait **toujours control plane d'abord**, puis les
workers un par un. La politique de version de Kubernetes impose que le kubelet
ne soit pas plus récent que l'API server, et `kubeadm` ne gère qu'un écart d'une
version mineure.

### 1. Control plane

Modifier le dépôt puis mettre à jour l'index :

```bash
sudo sed -i 's#v1\.36#v1.37#' /etc/apt/sources.list.d/kubernetes.list
cat /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update
```

Débloquer les paquets tenus, puis installer le `kubeadm` cible :

```bash
sudo apt-mark unhold kubeadm
sudo apt-get install -y kubeadm=1.37.0-*
kubeadm version -o short
```

Vérifier le plan de montée de version et l'appliquer :

```bash
sudo kubeadm upgrade plan
sudo kubeadm upgrade apply v1.37.0
```

Installer le `kubelet` et le `kubectl` correspondants, puis redémarrer le
kubelet :

```bash
sudo apt-mark unhold kubelet kubectl
sudo apt-get install -y kubelet=1.37.0-* kubectl=1.37.0-*
sudo systemctl daemon-reload
sudo systemctl restart kubelet
sudo apt-mark hold kubeadm kubelet kubectl
```

Le `hold` final n'est pas obligatoire pour l'exercice, mais c'est la bonne
pratique : il évite qu'une mise à jour non planifiée ne casse le cluster.

### 2. Workers

Pour **chaque** worker, depuis le control plane :

```bash
# lister les workers, puis choisir l'un d'eux
kubectl get nodes -l '!node-role.kubernetes.io/control-plane'
NODE="<nom-du-worker>"

kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data
```

Puis, sur le worker :

```bash
ssh "$NODE"

sudo sed -i 's#v1\.36#v1.37#' /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update

sudo apt-mark unhold kubeadm
sudo apt-get install -y kubeadm=1.37.0-*
sudo kubeadm upgrade node

sudo apt-mark unhold kubelet kubectl
sudo apt-get install -y kubelet=1.37.0-* kubectl=1.37.0-*
sudo systemctl daemon-reload
sudo systemctl restart kubelet
sudo apt-mark hold kubeadm kubelet kubectl
```

Enfin, uncordonner le worker depuis le control plane :

```bash
kubectl uncordon "$NODE"
```

Remarques :

- `kubectl drain --ignore-daemonsets` est indispensable car Cilium et
  `kube-proxy` sont des DaemonSets : leurs Pods sont ignorés lors de
  l'éviction, et ils redémarrent automatiquement avec le nouveau kubelet.
- `--delete-emptydir-data` autorise l'éviction des Pods qui utilisent des
  volumes `emptyDir`.
- `kubeadm upgrade node` sur un worker ne fait pas `apply` : il met à jour la
  configuration locale du nœud (kubelet, kube-proxy) pour la nouvelle version.
- Ne pas oublier `apt-mark unhold` avant chaque installation : sans cela,
  `apt-get install kubelet=1.37.0-*` refuse de modifier le paquet tenu.
- Ne pas lancer d'`apt-get upgrade` global et ne pas réinstaller Cilium : seuls
  les paquets Kubernetes (`kubeadm`, `kubelet`, `kubectl`) sont concernés.

## Vérification

```bash
kubectl get nodes -o wide
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.nodeInfo.kubeletVersion}{"\n"}{end}'
kubeadm version -o short

kubectl -n kube-system get deployment coredns
kubectl -n kube-system get daemonset cilium
kubectl -n kube-system get daemonset kube-proxy
kubectl -n kube-system get pods
```

Attendu :

- les trois nœuds sont `Ready` et affichent `v1.37.0` ;
- `kubeadm version -o short` renvoie `v1.37.0` ;
- CoreDNS, Cilium et `kube-proxy` sont entièrement `Ready` ;
- aucun nœud n'est resté cordonné (`kubectl get nodes` ne montre pas
  `SchedulingDisabled`).

Si un worker ne redevient pas `Ready`, consulter
`sudo journalctl -u kubelet -n 200` sur ce worker : le kubelet n'a peut-être
pas été installé dans la bonne version, ou le redémarrage a échoué.

## Pourquoi c'est réaliste

- **Ordre control plane d'abord** : l'API server doit être en v1.37 avant que
  les kubelets ne le soient. Un kubelet plus récent que l'API server n'est pas
  supporté, alors qu'un kubelet plus ancien (jusqu'à trois versions mineures)
  l'est. `kubeadm upgrade apply` met à jour le control plane, puis
  `kubeadm upgrade node` prépare chaque worker.
- **Paquets holdés** : le lab utilise `apt-mark hold` pour éviter les mises à
  jour involontaires. Une montée de version contrôlée commence donc par
  `apt-mark unhold`, et se termine par un nouveau `hold`.
- **Drain/uncordon** : drainer un worker évite d'interrompre des Pods
  applicatifs pendant le redémarrage du kubelet ; `--ignore-daemonsets` est
  nécessaire pour ne pas bloquer sur les DaemonSets.
- **Pas de downgrade dans reset.sh** : une fois les paquets et les nœuds en
  v1.37, revenir en v1.36 exigerait de réinstaller les paquets et de faire
  `kubeadm upgrade` dans l'autre sens, ce qui n'est pas supporté de façon
  fiable. Le lab Vagrant étant jetable, le plus propre est de le reconstruire.
