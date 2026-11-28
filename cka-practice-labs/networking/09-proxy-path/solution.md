# Solution — Proxy path

> À lire après avoir tenté l'exercice.

## Symptôme

Il n'y a pas de panne : le Service `web` répond correctement, mais
`kube-proxy` utilise le proxier **iptables**. L'objectif est de basculer vers
le proxier **IPVS** sans interrompre l'accès au Service existant.

```bash
kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.mode}{"\n"}'
```

Affiche `iptables` (ou rien, ce qui revient au mode iptables par défaut).

## Diagnostic

### 1. État actuel de kube-proxy

```bash
kubectl -n kube-system get configmap kube-proxy -o yaml
kubectl -n kube-system get daemonset kube-proxy
kubectl -n kube-system get pods -l k8s-app=kube-proxy -o wide
kubectl get nodes -o wide
```

Le ConfigMap contient `mode` ; le DaemonSet doit avoir un Pod par nœud, tous
`Ready`.

### 2. Modules noyau disponibles

```bash
lsmod | grep -E '^ip_vs'
lsmod | grep nf_conntrack
```

Le proxier IPVS a besoin de `ip_vs` et des ordonnanceurs (`ip_vs_rr`,
`ip_vs_wrr`, `ip_vs_sh`), ainsi que de `nf_conntrack`. Sur un nœud où ces
modules ne sont pas chargés, kube-proxy en mode IPVS échoue au démarrage ou
reste bloqué en `CrashLoopBackOff`.

## Correction

### 1. Charger les modules sur chaque nœud (avant le redémarrage)

Sur chaque nœud — localement sur le control plane, via `ssh` sur les workers :

```bash
sudo modprobe ip_vs
sudo modprobe ip_vs_rr
sudo modprobe ip_vs_wrr
sudo modprobe ip_vs_sh
sudo modprobe nf_conntrack
```

Rendre le chargement persistant au reboot :

```bash
cat <<'EOF' | sudo tee /etc/modules-load.d/kube-proxy-ipvs.conf
ip_vs
ip_vs_rr
ip_vs_wrr
ip_vs_sh
nf_conntrack
EOF
```

Contrôle immédiat :

```bash
lsmod | grep -E '^ip_vs'
```

### 2. Passer le ConfigMap en mode ipvs

```bash
kubectl -n kube-system edit configmap kube-proxy
```

Modifier la clé `mode` dans `data` :

```yaml
data:
  config.conf: |-
    # ...
  mode: "ipvs"
```

Ou, sans éditeur :

```bash
kubectl -n kube-system patch configmap kube-proxy --type merge \
  -p '{"data":{"mode":"ipvs"}}'
```

### 3. Redémarrer le DaemonSet

Le ConfigMap est monté dans les Pods `kube-proxy` : il faut recréer les Pods
pour que le nouveau mode soit lu.

```bash
kubectl -n kube-system rollout restart daemonset/kube-proxy
kubectl -n kube-system rollout status daemonset/kube-proxy --timeout=180s
```

### 4. Tracer le résultat

```bash
printf 'ipvs\n' > mode.txt
```

## Vérification

```bash
# Mode effectif
kubectl -n kube-system get configmap kube-proxy \
  -o jsonpath='{.data.mode}{"\n"}'

# Tous les Pods kube-proxy Ready
kubectl -n kube-system get daemonset kube-proxy
kubectl -n kube-system get pods -l k8s-app=kube-proxy -o wide

# Les logs doivent mentionner le proxier IPVS
kubectl -n kube-system logs daemonset/kube-proxy | grep -i 'ipvs'

# Le Service reste joignable
kubectl -n cka-n09 exec client -- \
  wget -q -O - -T 5 http://web.cka-n09.svc.cluster.local/
```

Avec `ipvsadm` installé sur un nœud, on peut aussi voir les Services IPVS :

```bash
sudo ipvsadm -Ln
```

kube-proxy crée une interface factice `kube-ipvs0` portant les adresses
ClusterIP, et `ipvsadm` liste les destinations vers les Pods.

## Pourquoi c'est réaliste

- **iptables** évalue une chaîne de règles linéaire par connexion ; le coût
  augmente avec le nombre de Services et d'endpoints. **IPVS** utilise des
  tables de hachage et un ordonnanceur noyau, ce qui passe mieux à l'échelle.
- IPVS est implémenté dans le noyau : sans `ip_vs` et les ordonnanceurs
  (`rr`, `wrr`, `sh`), kube-proxy ne peut pas fonctionner en ce mode. Charger
  les modules **avant** le redémarrage évite une indisponibilité du plan de
  données.
- Le mode est lu par kube-proxy au démarrage depuis le ConfigMap ; un simple
  `rollout restart` recrée les Pods et applique la configuration.
- Vérifier le Service depuis un Pod prouve que la bascule n'a pas cassé la
  résolution et l'acheminement existants.
