# Solution — Certificate lifecycle

> À lire après avoir tenté l'exercice.

## Symptôme

Les certificats servis par `kube-apiserver` et par etcd arrivent à expiration
dans 48 heures. Le cluster fonctionne encore, mais dès que `notAfter` sera
dépassé, les clients TLS (kubelet, kubectl, controller-manager, etc.) refuseront
la connexion et le cluster deviendra inutilisable.

## Diagnostic

### 1. Vérifier les dates d'expiration

```bash
sudo kubeadm certs check-expiration
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -dates -subject
openssl x509 -in /etc/kubernetes/pki/etcd/server.crt -noout -dates -subject
```

`check-expiration` affiche environ `2d` pour `apiserver` et `etcd-server`, alors
que les autres certificats du plan de contrôle sont valides un an.

### 2. Vérifier les SAN et l'autorité de certification

```bash
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -ext subjectAltName
openssl x509 -in /etc/kubernetes/pki/etcd/server.crt -noout -ext subjectAltName
openssl verify -CAfile /etc/kubernetes/pki/ca.crt /etc/kubernetes/pki/apiserver.crt
openssl verify -CAfile /etc/kubernetes/pki/etcd/ca.crt /etc/kubernetes/pki/etcd/server.crt
```

Les SAN doivent rester identiques après renouvellement : nom DNS du nœud, nom
`kubernetes`, `kubernetes.default.svc.cluster.local`, IP du service et du nœud,
etc. Les CAs ne doivent pas changer.

### 3. Relever les empreintes des CAs

```bash
openssl x509 -in /etc/kubernetes/pki/ca.crt -noout -fingerprint -sha256
openssl x509 -in /etc/kubernetes/pki/etcd/ca.crt -noout -fingerprint -sha256
```

Elles sont enregistrées par `setup.sh` dans `ca.sha256` et doivent rester
identiques.

## Correction

### Méthode recommandée : kubeadm

kubeadm réutilise la clé privée existante, relit le sujet et les SAN du
certificat courant, et signe avec la CA existante :

```bash
sudo kubeadm certs renew apiserver
sudo kubeadm certs renew etcd-server
```

`kubeadm certs renew all` fonctionnerait aussi, mais renouvelle tous les
certificats feuilles, ce qui est plus large que demandé.

### Méthode manuelle : openssl

On régénère chaque certificat avec le même CN, les mêmes SAN et la même CA. La
phase de préparation a créé des certificats de 2 jours ; l'objectif étant ici
≥ 300 jours, on signe pour 365 jours. Exemple pour l'apiserver :

```bash
CRT=/etc/kubernetes/pki/apiserver.crt
KEY=/etc/kubernetes/pki/apiserver.key
CA=/etc/kubernetes/pki/ca.crt
CAKEY=/etc/kubernetes/pki/ca.key

CN=$(sudo openssl x509 -in "$CRT" -noout -subject -nameopt multiline \
  | sed -n 's/^[[:space:]]*commonName[[:space:]]*=[[:space:]]*//p' | head -n1)
SANS=$(sudo openssl x509 -in "$CRT" -noout -ext subjectAltName \
  | sed -n '2,$p' | sed -E 's/IP[[:space:]]*Address:/IP:/g' | tr -d '[:space:]')

TMP=$(mktemp -d)
printf 'subjectAltName=%s\n' "$SANS" > "$TMP/ext"
sudo openssl req -new -batch -key "$KEY" -subj "/CN=$CN" -out "$TMP/cert.csr"
sudo openssl x509 -req -in "$TMP/cert.csr" \
  -CA "$CA" -CAkey "$CAKEY" -set_serial "0x$(openssl rand -hex 16)" \
  -days 365 -extfile "$TMP/ext" -out "$TMP/cert.crt"

# Préserver le propriétaire et les droits
OWNER=$(sudo stat -c '%u:%g' "$CRT")
MODE=$(sudo stat -c '%a' "$CRT")
sudo cp "$TMP/cert.crt" "$CRT"
sudo chown "$OWNER" "$CRT"
sudo chmod "$MODE" "$CRT"
sudo rm -rf "$TMP"
```

La même recette s'applique au certificat etcd, avec
`CA=/etc/kubernetes/pki/etcd/ca.crt`,
`CAKEY=/etc/kubernetes/pki/etcd/ca.key` et
`KEY=/etc/kubernetes/pki/etcd/server.key`.

### Recharger les certificats

kube-apiserver et etcd lisent leurs certificats au démarrage. Il faut donc
recréer les Pods statiques. Le kubelet surveille `/etc/kubernetes/manifests` :
sortir puis remettre les manifestes force l'arrêt puis le redémarrage des
conteneurs.

```bash
sudo mv /etc/kubernetes/manifests/etcd.yaml /etc/kubernetes/etcd.yaml.cka
sudo mv /etc/kubernetes/manifests/kube-apiserver.yaml /etc/kubernetes/kube-apiserver.yaml.cka
sleep 10
sudo mv /etc/kubernetes/etcd.yaml.cka /etc/kubernetes/manifests/etcd.yaml
sleep 5
sudo mv /etc/kubernetes/kube-apiserver.yaml.cka /etc/kubernetes/manifests/kube-apiserver.yaml
```

On peut aussi supprimer les Pods miroirs
(`kubectl -n kube-system delete pod kube-apiserver-<nœud> etcd-<nœud>`), mais le
déplacement des manifestes est plus fiable : le contenu change réellement et le
kubelet recrée les conteneurs avec les nouveaux certificats.

Attendre ensuite que l'API revienne :

```bash
kubectl get --raw=/readyz
```

## Vérification

```bash
sudo kubeadm certs check-expiration
openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/apiserver.crt && echo OK
openssl x509 -checkend 25920000 -noout -in /etc/kubernetes/pki/etcd/server.crt && echo OK
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -subject -ext subjectAltName
kubectl -n kube-system get pods -l component=kube-apiserver
kubectl -n kube-system get pods -l component=etcd
kubectl get --raw=/readyz
```

`-checkend 25920000` (300 jours) doit réussir pour les deux certificats, les SAN
doivent être inchangés, les Pods statiques doivent être `1/1 Running` et
`/readyz` doit répondre `ok`.

## Sauvegarde et retour arrière

`setup.sh` sauvegarde les certificats et clés d'origine dans `pki/` et les
empreintes des CAs dans `ca.sha256`. En cas de problème, `reset.sh` restaure ces
fichiers, redémarre les Pods statiques et attend l'API. On peut aussi restaurer
manuellement :

```bash
sudo cp pki/apiserver.crt /etc/kubernetes/pki/apiserver.crt
sudo cp pki/apiserver.key /etc/kubernetes/pki/apiserver.key
sudo cp pki/etcd/server.crt /etc/kubernetes/pki/etcd/server.crt
sudo cp pki/etcd/server.key /etc/kubernetes/pki/etcd/server.key
```

## Pourquoi c'est réaliste

- L'expiration des certificats du plan de contrôle est une cause classique
  d'indisponibilité d'un cluster kubeadm : au-delà de `notAfter`, le kubelet et
  kubectl rejettent le certificat du serveur, et le cluster devient
  inutilisable alors que les conteneurs tournent encore.
- Le renouvellement doit conserver la même CA, sinon tous les composants qui
  font confiance à `ca.crt` (kubelet, proxy, controller-manager, scheduler)
  rejetteraient les nouveaux certificats ; il faudrait alors redistribuer la
  nouvelle CA partout.
- Les certificats ne sont lus qu'au démarrage des composants : renouveler les
  fichiers sans redémarrer kube-apiserver et etcd laisse les anciennes
  connexions TLS en place.
- `kubeadm certs renew all` est plus large que nécessaire ; renouveler
  uniquement `apiserver` et `etcd-server` limite le périmètre et le risque.
