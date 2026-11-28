# Solution — Renouvellement des certificats du control plane

> À lire après avoir tenté l'exercice.

## Symptôme

Le cluster fonctionne encore, mais les certificats du control plane approchent
de leur date d'expiration. Si rien n'est fait, `kube-apiserver`,
`kube-controller-manager`, `kube-scheduler`, etcd et les clients kubeadm
cesseront de fonctionner à la même échéance (par défaut un an après
l'installation). L'API renverra alors des erreurs de type
`x509: certificate has expired or is not yet valid`, et le cluster deviendra
inutilisable.

## Diagnostic

Lister l'état des certificats gérés par kubeadm :

```bash
sudo kubeadm certs check-expiration
```

La sortie contient une ligne par certificat (`apiserver`,
`apiserver-kubelet-client`, `front-proxy-client`, `etcd-server`,
`etcd-peer`, `etcd-healthcheck-client`, ainsi que les certificats clients des
kubeconfigs). La colonne `RESIDUAL TIME` indique le temps restant.

Compléter avec OpenSSL et l'état des composants :

```bash
sudo openssl x509 -enddate -noout -in /etc/kubernetes/pki/apiserver.crt
sudo openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/apiserver.crt \
  && echo "valid for at least 300 days"
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl get --raw=/readyz
```

## Correction

### 1. Renouveler tous les certificats kubeadm

```bash
sudo kubeadm certs renew all
```

`renew all` renouvelle :

- les certificats serveur et client du control plane
  (`apiserver`, `apiserver-kubelet-client`, `front-proxy-client`) ;
- les certificats etcd (`etcd-server`, `etcd-peer`,
  `etcd-healthcheck-client`) ;
- les certificats clients embarqués dans les kubeconfigs
  `/etc/kubernetes/admin.conf`, `controller-manager.conf`, `scheduler.conf`
  et `kubelet.conf`.

Le renouvellement est local et idempotent. Il **ne touche pas** aux autorités
de certification (`ca.crt` / `ca.key` et `front-proxy-ca.crt` / `.key`) : le
cluster CA reste identique, donc aucun nœud n'a besoin de recevoir une
nouvelle CA.

### 2. Redémarrer les Pods statiques du control plane

Les composants ont chargé leurs anciens certificats en mémoire au démarrage :
il faut redémarrer leurs conteneurs pour qu'ils lisent les nouveaux fichiers.

Méthode robuste, valable partout : retirer temporairement chaque manifeste
statique puis le remettre. Le kubelet arrête le Pod quand le manifeste
disparaît, puis le recrée quand il réapparaît.

```bash
restart_static_pod() {
  local component="$1"
  local manifest="/etc/kubernetes/manifests/${component}.yaml"
  sudo mv "$manifest" "/tmp/${component}.yaml"
  sleep 15
  sudo mv "/tmp/${component}.yaml" "$manifest"
  sleep 15
}

sudo cp -a /etc/kubernetes/manifests /tmp/manifests-backup
restart_static_pod etcd
restart_static_pod kube-apiserver
restart_static_pod kube-controller-manager
restart_static_pod kube-scheduler
```

Pendant le redémarrage de `kube-apiserver`, `kubectl` est momentanément
indisponible : c'est normal. Attendre quelques dizaines de secondes avant de
retester.

Alternative si `crictl` est disponible : arrêter le conteneur du composant ;
le kubelet le redémarre automatiquement (politique `Always`) :

```bash
sudo crictl ps --name kube-apiserver
sudo crictl stop <container-id>
```

Ne pas se contenter de supprimer le Pod miroir (`kubectl delete pod
kube-apiserver-<node>`) : le kubelet recrée le miroir sans nécessairement
redémarrer le processus, qui garderait alors l'ancien certificat en mémoire.

Si `kubelet.conf` a été renouvelé, redémarrer aussi le kubelet :

```bash
sudo systemctl restart kubelet
```

### 3. Écrire le rapport d'expiration

Depuis le répertoire de l'exercice :

```bash
sudo kubeadm certs check-expiration > cert-expiration.txt
```

Le fichier doit contenir la ligne du certificat `apiserver` avec une date
d'expiration postérieure au renouvellement.

## Vérification

```bash
sudo kubeadm certs check-expiration
sudo openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/apiserver.crt \
  && echo "OK: plus de 300 jours"
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl get --raw=/readyz
```

Résultats attendus : les certificats affichent environ un an de validité
restante, le Pod `kube-apiserver` est `Running` et `Ready`, `/readyz` renvoie
`ok`, et `cert-expiration.txt` contient l'entrée `apiserver`.

## Remarque sur reset.sh

`reset.sh` supprime seulement `cert-expiration.txt` et `before.txt`. Le
renouvellement n'est **pas** annulé : il est idempotent, sans effet de bord et
conserve la même CA. Rejouer `setup.sh` sur un cluster déjà renouvelé est donc
sans danger.

## Pourquoi c'est réaliste

- L'expiration des certificats kubeadm est l'une des causes d'incident les
  plus classiques sur un cluster qui n'a pas été mis à jour pendant un an :
  l'API cesse de répondre d'un coup.
- `kubeadm certs renew` est la procédure officielle ; elle conserve la CA et
  n'exige pas de réinitialiser le cluster ni de rejoindre les nœuds.
- Renouveler les fichiers ne suffit pas : chaque composant doit être
  redémarré pour recharger son certificat. C'est l'étape la plus souvent
  oubliée.
- Comprendre que la CA ne change pas est essentiel : sinon on croit à tort
  qu'il faut redistribuer des certificats aux workers, ce qui n'est pas le
  cas ici.
