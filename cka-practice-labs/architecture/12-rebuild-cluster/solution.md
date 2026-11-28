# Solution — Rebuild the cluster from scratch

> À lire après avoir tenté l'exercice.

## Symptôme

Toute commande `kubectl` échoue :

```text
The connection to the server 192.168.56.10:6443 was refused - did you specify the right host or port?
```

Le cluster n'existe plus :

- `/etc/kubernetes/admin.conf` a disparu (ou n'est plus valide) ;
- le kubelet est arrêté sur les trois nœuds ;
- `/etc/cni/net.d` a été vidé ;
- les nœuds ne sont plus enregistrés.

Les fichiers `kubeadm-config.yaml` et `workers.txt` ont été laissés dans le
répertoire de l'exercice pour reconstruire le cluster.

## Diagnostic

### 1. Vérifier l'état local du control plane

```bash
sudo ls -la /etc/kubernetes
sudo systemctl status kubelet --no-pager
sudo crictl ps -a
```

`/etc/kubernetes` est vide ou incomplet, le kubelet est `inactive`, et plus
aucun conteneur `kube-apiserver` ou `etcd` ne tourne. Le runtime containerd,
lui, est toujours actif : c'est normal, l'énoncé interdit de le supprimer.

### 2. Lire la configuration fournie

```bash
cat kubeadm-config.yaml
cat workers.txt
```

```yaml
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
kubernetesVersion: v1.36.7
controlPlaneEndpoint: 192.168.56.10:6443
networking:
  podSubnet: 10.244.0.0/16
  serviceSubnet: 10.96.0.0/12
apiServer:
  certSANs:
    - 192.168.56.10
    - <nom du control plane>
    - 127.0.0.1
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: 192.168.56.10
  bindPort: 6443
nodeRegistration:
  criSocket: unix:///var/run/containerd/containerd.sock
```

`workers.txt` contient les deux noms de workers, un par ligne.

### 3. Vérifier les prérequis

```bash
command -v kubeadm cilium kubectl
while read -r node; do ssh "$node" true; done < workers.txt
```

Les anciens conteneurs Cilium ou les règles iptables peuvent subsister ; ils
n'empêchent pas un `kubeadm init` propre sur un nœud dont `/var/lib/etcd` et
`/etc/cni/net.d` ont été nettoyés.

## Correction

### 1. Initialiser le control plane

Depuis le control plane, dans le répertoire de l'exercice :

```bash
sudo kubeadm init --config kubeadm-config.yaml
```

`kubeadm` génère une nouvelle autorité de certification, de nouveaux
certificats d'API server (avec les SAN de la configuration), un nouveau
`admin.conf`, et démarre les static Pods `kube-apiserver`, `etcd`,
`kube-controller-manager` et `kube-scheduler`.

### 2. Installer le kubeconfig admin

```bash
mkdir -p "$HOME/.kube"
sudo cp /etc/kubernetes/admin.conf "$HOME/.kube/config"
sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"
chmod 600 "$HOME/.kube/config"

kubectl get nodes
```

L'ancien `$HOME/.kube/config` ne fonctionne plus : il contient un certificat
client signé par l'ancienne CA, rejeté par la nouvelle API. Copier le nouveau
`admin.conf` est donc obligatoire, pas seulement une commodité.

### 3. Installer Cilium

```bash
cilium install --set ipam.mode=kubernetes
```

Ensuite, il faut permettre aux DaemonSets Cilium de démarrer sur les nœuds
`NotReady` (phase de bootstrap du CNI) :

```bash
for ds in cilium cilium-envoy; do
  if kubectl -n kube-system get daemonset "$ds" >/dev/null 2>&1; then
    kubectl -n kube-system patch daemonset "$ds" --type=merge \
      -p '{"spec":{"template":{"spec":{"tolerations":[{"operator":"Exists"}]}}}}'
  fi
done

kubectl -n kube-system rollout status daemonset/cilium --timeout=10m
```

La toleration `{"operator":"Exists"}` sans clé ni effet tolère **tous** les
taints. C'est indispensable : un nœud sans CNI reste `NotReady` et porte
notamment le taint `node.kubernetes.io/not-ready:NoExecute`. Si l'agent Cilium
ne tolère pas ce taint, il n'est jamais planifié, le nœud ne reçoit jamais de
CNI et ne devient jamais `Ready` : blocage circulaire.

### 4. Rejoindre les workers

```bash
JOIN_COMMAND="$(sudo kubeadm token create --print-join-command)"
echo "$JOIN_COMMAND"

for node in $(cat workers.txt); do
  ssh "$node" "sudo $JOIN_COMMAND"
done
```

La commande générée contient un token de bootstrap frais et
`--discovery-token-ca-cert-hash sha256:...`. Le hash permet au worker de
vérifier qu'il parle bien à la CA du nouveau cluster avant de faire confiance
au token. Sans ce hash (ou avec un ancien token), le join échoue.

Suivre l'arrivée des nœuds :

```bash
kubectl get nodes -w
```

Attendre que les trois nœuds soient `Ready`. Cilium se charge alors de créer
les Pods sur les workers ; CoreDNS et `kube-proxy` deviennent `Ready` à leur
tour.

### 5. Créer la charge de test

```bash
kubectl create namespace cka-a12
```

Puis le Deployment `smoke` (YAML, version la plus lisible) :

```bash
cat <<'YAML' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: smoke
  namespace: cka-a12
spec:
  replicas: 1
  selector:
    matchLabels:
      app: smoke
  template:
    metadata:
      labels:
        app: smoke
    spec:
      containers:
        - name: smoke
          image: busybox:1.36
          command: ["sh", "-c", "sleep 3600"]
YAML
```

Ou en impératif :

```bash
kubectl -n cka-a12 create deployment smoke \
  --image=busybox:1.36 --replicas=1 -- sh -c 'sleep 3600'
```

## Vérification

```bash
kubectl get nodes -o wide
kubectl -n kube-system get pods
kubectl -n kube-system get deployment coredns
kubectl -n kube-system get daemonset cilium kube-proxy

kubectl -n cka-a12 get deployment,pods
kubectl -n cka-a12 exec deployment/smoke -- \
  nslookup kubernetes.default.svc.cluster.local
```

Attendu :

- exactement 3 nœuds, tous `Ready` ;
- CoreDNS, Cilium et `kube-proxy` entièrement `Ready` ;
- le Deployment `smoke` est `1/1` ;
- `nslookup` renvoie le nom `kubernetes.default.svc.cluster.local` et
  l'adresse du Service `kubernetes` (généralement `10.96.0.1`).

## Pourquoi c'est réaliste

- **Nouvelle CA, nouveau `admin.conf`** : `kubeadm init` recrée une CA et des
  certificats. L'ancien kubeconfig contient un certificat client signé par
  l'ancienne CA ; l'API le rejette. Il faut donc remplacer
  `$HOME/.kube/config`, même si l'adresse `192.168.56.10:6443` n'a pas changé.
- **Control plane endpoint et SAN** : `controlPlaneEndpoint` et
  `advertiseAddress` fixent l'adresse utilisée par les workers et par
  `kubectl`. Les `certSANs` doivent couvrir cette IP, le nom d'hôte du control
  plane et `127.0.0.1` ; sinon les clients échouent en TLS
  (`x509: certificate is valid for ...`).
- **Pod subnet** : `podSubnet: 10.244.0.0/16` alimente le
  kube-controller-manager, qui alloue un CIDR par nœud. Avec
  `ipam.mode=kubernetes`, Cilium lit ce CIDR sur chaque nœud. Changer le
  subnet sans changer Cilium casserait l'attribution des adresses de Pods.
- **Tolerations de bootstrap du CNI** : tant qu'aucun CNI n'est configuré, les
  nœuds sont `NotReady`. Cilium doit tolérer les taints `not-ready` et
  `unreachable` pour pouvoir démarrer malgré cet état, sinon le cluster ne peut
  jamais sortir de l'œuf et de la poule. Une toleration `Exists` sans clé est la
  façon la plus simple de couvrir tous les taints de bootstrap.
- **Données etcd** : `kubeadm reset` ne garantit pas un `/var/lib/etcd` vierge.
  Pour une reconstruction réellement « from scratch », il faut supprimer ce
  répertoire avant `kubeadm init`, sinon l'ancien état peut réapparaître.
- **Ordre CNI puis join** : Cilium est installé dès que le control plane
  répond, avant le join des workers. Ainsi, quand un worker rejoint, l'agent
  Cilium est déjà prêt à s'y déployer et le nœud devient `Ready` rapidement.
- **Reset idempotent** : si le cluster est déjà sain avec 3 nœuds `Ready`,
  `reset.sh` se contente de supprimer le namespace `cka-a12`. Sinon il
  réinitialise le control plane, réinstalle Cilium et rejoint les workers
  manquants avec un token frais.
