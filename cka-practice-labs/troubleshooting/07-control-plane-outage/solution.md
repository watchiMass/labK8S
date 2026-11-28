# Solution — Control-plane outage

> À lire après avoir tenté l'exercice.

## Symptôme

Toute commande `kubectl` échoue immédiatement :

```text
The connection to the server 192.168.56.10:6443 was refused - did you specify the right host or port?
```

Le cluster n'est pas perdu : c'est l'API server qui ne démarre plus. Comme
`kubectl` passe par cette API, il faut d'abord regarder le nœud et le kubelet,
pas le cluster.

## Diagnostic

### 1. Le kubelet et les conteneurs statiques

Sur le nœud control-plane, `kubectl` est inutilisable ; on inspecte donc
directement le runtime de conteneurs :

```bash
sudo crictl ps -a | grep -E 'kube-apiserver|etcd'
```

On voit un conteneur `kube-apiserver` en état `Exited` (ou qui redémarre en
boucle) alors que `etcd` tourne. Les logs du conteneur donnent la cause :

```bash
sudo crictl logs <kube-apiserver-container-id>
```

ou, côté kubelet :

```bash
sudo journalctl -u kubelet -n 200 --no-pager | grep -i apiserver
```

Les logs contiennent une erreur du type :

```text
{"level":"fatal","msg":"failed to create listener: ..."}
{"level":"warn","msg":"... dial tcp 127.0.0.1:2378: connect: connection refused"}
{"level":"fatal","msg":"... couldn't connect to etcd ..."}
```

L'API server tente de joindre etcd sur `127.0.0.1:2378`, alors qu'etcd écoute
sur `2379`.

### 2. Le manifeste statique

Le Pod `kube-apiserver` n'est pas géré par un Deployment : c'est un **static
Pod** lu par le kubelet dans `/etc/kubernetes/manifests`. On inspecte donc le
fichier :

```bash
sudo grep -n -- '--etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml
```

Résultat :

```text
- --etcd-servers=https://127.0.0.1:2378
```

Le port a été remplacé par `2378` ; etcd n'écoute pas sur ce port, donc
l'apiserver ne peut pas démarrer. C'est l'unique panne : le binaire, les
certificats et etcd sont sains.

## Correction

Corriger le drapeau dans le manifeste statique :

```bash
sudo sed -i \
  's#--etcd-servers=https://127.0.0.1:2378#--etcd-servers=https://127.0.0.1:2379#' \
  /etc/kubernetes/manifests/kube-apiserver.yaml
```

Ou en éditant le fichier :

```bash
sudo vi /etc/kubernetes/manifests/kube-apiserver.yaml
# remplacer 2378 par 2379
```

Aucun `kubectl apply` ni redémarrage manuel n'est nécessaire : le kubelet
surveille le répertoire des manifestes. Dès que le fichier change, il recrée le
conteneur `kube-apiserver` avec le bon argument. On peut suivre le
redémarrage avec :

```bash
sudo crictl ps -a | grep kube-apiserver
sudo journalctl -u kubelet -f
```

Une sauvegarde du manifeste d'origine a été déposée par `setup.sh` dans le
répertoire de l'exercice (`kube-apiserver.yaml.orig`). La restaurer produit le
même résultat :

```bash
sudo cp kube-apiserver.yaml.orig /etc/kubernetes/manifests/kube-apiserver.yaml
```

mais l'intérêt de l'exercice est d'identifier et de corriger le drapeau fautif.

## Vérification

```bash
kubectl get --raw=/readyz
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl -n kube-system get pods -l component=etcd

kubectl -n cka-t07 get configmap baseline -o jsonpath='{.data.state}'; echo
kubectl -n cka-t07 get deployment,pods
```

Attendu :

- `/readyz` répond `ok` ;
- les static Pods `kube-apiserver-<node>` et `etcd-<node>` sont `Running` et
  `1/1 Ready` ;
- la ConfigMap `baseline` vaut toujours `state=before-outage` ;
- le Deployment `probe` est `1/1` et son Pod est `Running`.

Aucune donnée n'a été perdue car etcd n'a jamais été arrêté : c'est seulement
l'apiserver qui ne savait plus s'y connecter.

## Pourquoi c'est réaliste

- Un static Pod est créé par le kubelet à partir d'un fichier de
  `/etc/kubernetes/manifests`. Si l'argument `--etcd-servers` est faux,
  l'apiserver redémarre en boucle et l'API disparaît, alors que le nœud reste
  `Ready` et qu'etcd continue de servir les données.
- La panne est « totale » du point de vue de l'utilisateur (`kubectl` ne
  répond plus), mais elle est locale et réversible. C'est un scénario classique
  de mauvais paramétrage d'un composant du control-plane.
- `kubeadm reset` serait une très mauvaise réaction : il arrête les composants,
  supprime les configurations et peut détruire les données etcd et les
  certificats. Corriger le manifeste est suffisant et non destructif.
- `sudo systemctl restart kubelet` n'est pas nécessaire ici : le kubelet détecte
  seul la modification du manifeste et recrée le conteneur statique.
