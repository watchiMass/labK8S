# Solution — Rejoindre un nœud worker

> À lire après avoir tenté l'exercice.

## Symptôme

`kubectl get nodes` ne liste plus le worker enregistré dans `node.txt`. Le
DaemonSet `node-agent` n'a plus de Pod sur ce nœud, et le service `kubelet` y
est arrêté. Le reste du cluster (control plane et second worker) fonctionne
normalement.

## Diagnostic

### 1. Identifier le nœud cible

```bash
cat node.txt
kubectl get nodes -o wide
kubectl -n cka-a05 get pods -l app=node-agent -o wide
```

Le nom lu dans `node.txt` n'apparaît pas dans `kubectl get nodes`, et aucun Pod
`node-agent` ne porte ce `spec.nodeName`.

### 2. Vérifier l'état local du worker

```bash
NODE=$(cat node.txt)
ssh "$NODE" 'systemctl is-active kubelet'
ssh "$NODE" 'ls -l /etc/kubernetes/kubelet.conf /etc/kubernetes/pki 2>&1'
ssh "$NODE" 'sudo journalctl -u kubelet -n 40 --no-pager'
```

Après un `kubeadm reset`, le fichier `/etc/kubernetes/kubelet.conf`, les
certificats du nœud et la configuration CNI ont disparu. Le kubelet n'a donc
plus d'identité pour s'enregistrer : il ne suffit pas de le redémarrer, il faut
refaire un `kubeadm join`. Côté API, l'objet Node a lui aussi été supprimé.

### 3. Vérifier qu'aucun autre nœud n'est affecté

```bash
kubectl get nodes
kubectl get pods -A -o wide | grep -v Running
```

Le control plane et le second worker doivent rester `Ready` : il n'est pas
nécessaire de recréer le cluster.

## Correction

### 1. Générer une commande de jointure sur le control plane

```bash
NODE=$(cat node.txt)
JOIN=$(sudo kubeadm token create --print-join-command)
echo "$JOIN"
```

La commande produite ressemble à :

```text
kubeadm join <control-plane-endpoint> --token <token> --discovery-token-ca-cert-hash sha256:<hash>
```

`kubeadm token create` fabrique un **bootstrap token** (durée de vie 24 h par
défaut) et `--print-join-command` ajoute l'empreinte du certificat CA du
cluster. Cette empreinte empêche un attaquant de se faire passer pour l'API
pendant le TLS bootstrap.

Pour un token qui n'expire pas (lab uniquement) :

```bash
sudo kubeadm token create --ttl 0 --print-join-command
```

### 2. Exécuter la jointure sur le worker

```bash
ssh "$NODE" "sudo $JOIN"
```

Le kubelet utilise le token pour envoyer une demande de certificat (CSR) au
control plane. kubeadm a créé le RoleBinding
`kubeadm:kubelet-bootstrap` qui autorise ce groupe à soumettre des CSR, puis
l'approbation automatique transforme la CSR en certificat client signé par la
CA du cluster. Le kubelet écrit alors `/etc/kubernetes/kubelet.conf` et
s'enregistre comme Node.

Si la jointure échoue parce que le nœud se croit déjà membre :

```bash
ssh "$NODE" 'sudo kubeadm reset -f'
ssh "$NODE" 'sudo rm -rf /etc/cni/net.d/*'
ssh "$NODE" "sudo $JOIN"
```

`kubeadm reset` supprime la configuration kubelet, les certificats du nœud,
le répertoire `/var/lib/kubelet` et les fichiers CNI. C'est exactement l'état
dans lequel le scénario a laissé le worker.

### 3. Laisser le CNI réinstaller la configuration réseau

Le DaemonSet Cilium (déjà présent dans le cluster) programme un agent sur le
nouveau nœud et réécrit `/etc/cni/net.d`. Le nœud passe `Ready` quand le
kubelet peut joindre l'API et que le réseau du Pod est initialisé.

## Vérification

```bash
NODE=$(cat node.txt)
kubectl get node "$NODE" -o wide
kubectl -n cka-a05 get pods -l app=node-agent -o wide
ssh "$NODE" systemctl is-active kubelet
```

Attendu :

- le nœud est listé et affiche `Ready` ;
- un Pod `node-agent` est `Running` avec `spec.nodeName` égal au nœud ;
- `systemctl is-active kubelet` renvoie `active` ;
- les deux autres nœuds sont toujours `Ready`.

## Pourquoi c'est réaliste

- En production, un worker peut être réinstallé, avoir subi une panne disque ou
  avoir été volontairement retiré pour maintenance. On le remet dans le
  cluster avec `kubeadm join`, sans toucher au control plane.
- Un nœud « reset » n'a plus ni certificat client ni configuration kubelet :
  démarrer le service ne suffit pas, il faut une nouvelle jointure TLS.
- Les bootstrap tokens expirent (24 h par défaut). Une commande de jointure
  gardée dans un runbook depuis la veille échoue souvent ; il faut en générer
  une nouvelle.
- Le hash CA fait partie du mécanisme de confiance : le kubelet refuse de
  parler à un endpoint dont la CA ne correspond pas.
