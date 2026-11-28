# Rapport de validation

Date : 2026-11-28
Cluster de test : Vagrant 3 nœuds (base + node01 + node02), Kubernetes
v1.36.7 au départ, Cilium 1.20.3, containerd 2.2.1. La série A11 a ensuite
mis le cluster en v1.37.0 (voir « Limites »).

## Méthode

Pour chaque unité :

1. `bash setup.sh` sur le nœud de contrôle (ou depuis l'hôte pour les
   exercices purement API) ;
2. `bash validate.sh` → doit **échouer** ;
3. application de `solution.md` ;
4. `bash validate.sh` → doit **réussir** ;
5. `bash reset.sh` → vérification de l'état propre et de l'idempotence ;
6. pour les exercices destructifs (A05, A10–A12, N12, ME01), vérification
   supplémentaire de la restauration du cluster après `reset.sh`.

Les validations sont comportementales : connectivité HTTP/DNS, endpoints,
placement des Pods, journaux, `kubectl auth can-i`, versions de nœuds, etc.

## Résultat global

**38 unités sur 38 validées** : 36 exercices + 2 mini-examens.
Tous les `validate.sh` échouent avant la solution et passent après ; tous les
`reset.sh` testés ramènent l'environnement à un état propre.

| Série | Unités | Validation |
|---|---|---|
| Troubleshooting | T01–T12 | 12/12 PASS |
| Architecture | A01–A12 | 12/12 PASS |
| Networking | N01–N12 | 12/12 PASS |
| Mini-examens | ME01, ME02 | 2/2 PASS (100/100 chacun) |

### Détail

| Unité | Résultat | Points testés |
|---|---|---|
| T01 Worker node recovery | PASS | kubelet actif/enabled, nœud Ready, probe planifié |
| T02 Batch workload placement | PASS | taint conservé, Pod sur le nœud réservé |
| T03 Orders API restart loop | PASS | ConfigMap intacte, Pod stable, logs |
| T04 Catalog rollout blocked | PASS | image approuvée, 2/2 Ready, plus d'ImagePullBackOff |
| T05 Service reachability | PASS | ClusterIP stable, 2 endpoints, HTTP 200 |
| T06 Scheduling stall | PASS | scheduler Ready, Deployment planifié |
| T07 Control-plane outage | PASS | API, etcd, données intactes |
| T08 Name resolution | PASS | CoreDNS Ready, résolution Service et kubernetes.default |
| T09 Access denied | PASS | RBAC corrigé, least privilege, REPORT_OK |
| T10 Traffic isolation | PASS | client/admin autorisés, blocked refusé, default-deny |
| T11 Volume binding | PASS | PVC Bound, Pod sur le bon nœud, /data/ready |
| T12 Certificate lifecycle | PASS | 2 certificats > 300 jours, CA inchangée, API saine |
| A01 Scoped RBAC | PASS | get/list Pods, pas de Secrets/autres namespaces |
| A02 ServiceAccount access | PASS | ClusterRole nodes, token réel, pas de Secrets |
| A03 Worker node maintenance | PASS | cordon/drain, 4/4 Ready, nœud vide |
| A04 Control-plane certificate renewal | PASS | renouvellement, cert-expiration.txt, API |
| A05 Rejoin a worker node | PASS | nœud réinséré, kubelet actif, DaemonSet |
| A06 etcd snapshot and restore | PASS | snapshot valide, ConfigMap restaurée, etcd/API |
| A07 Helm release lifecycle | PASS | install/upgrade/rollback, révision 3, 2/2 |
| A08 Kustomize production overlay | PASS | prod-web 3/3, image/labels, base intacte |
| A09 Custom resource and operator | PASS | CRD Established, operator Ready, réconciliation |
| A10 Worker runtime recovery | PASS | containerd/kubelet, CRI, nœud Ready, probe |
| A11 Cluster upgrade | PASS | 3 nœuds + kubeadm v1.37.0, composants Ready |
| A12 Rebuild the cluster from scratch | PASS | init, Cilium, join, 3 nœuds, DNS, smoke |
| N01 Service types | PASS | ClusterIP/NodePort/headless, DNS, endpoints |
| N02 External endpoints | PASS | Service sans sélecteur, EndpointSlice manuel |
| N03 Cluster DNS customization | PASS | rewrite CoreDNS, résolution, DNS existant |
| N04 Ingress routing | PASS | /a et /b via ingress-nginx |
| N05 Ingress policy | PASS | frontend/monitor autorisés, other/intruder refusés |
| N06 Egress policy | PASS | DNS, api par sélecteurs, 1.1.1.1 via ipBlock, 1.0.0.1 refusé |
| N07 Gateway route | PASS | Gateway/HTTPRoute, hostnames, poids |
| N08 Load balancer | PASS | pool/L2, EXTERNAL-IP, HTTP 200 |
| N09 Proxy path | PASS | kube-proxy IPVS, 3/3, Service joignable |
| N10 Policy matrix | PASS | matrice complète + DNS, default-deny conservés |
| N11 TLS and isolation | PASS | Secret TLS, HTTPS, accès direct bloqué |
| N12 CNI recovery | PASS | Cilium 3/3, probe Ready, DNS et ping inter-nœuds |
| ME01 Recovery under pressure | PASS | 100/100 (nœud, scheduler, service, RBAC, stockage) |
| ME02 Network and delivery | PASS | 100/100 (Ingress, NetworkPolicy, Gateway, Helm, RBAC) |

## Problèmes trouvés et corrigés pendant la validation

1. **Durations `kubectl`** — `kubectl rollout status --timeout=240` échoue
   immédiatement (unité manquante). Ajout d'un helper `duration` dans
   `lib/common.sh`.
2. **T02** — sans `nodeSelector`, le scheduler plaçait le Pod sur le nœud non
   tainté. Le Deployment est désormais épinglé au nœud réservé.
3. **T03** — un conteneur sans readiness probe est brièvement `Ready` à chaque
   redémarrage. Le validateur attend une stabilité de 6 s.
4. **T01 / A10** — le Pod `probe` restait Pending juste après le retour du nœud
   Ready. Attente bornée de la planification ajoutée.
5. **T06 / T08 / T12** — `local timeout="$1" end=$((...timeout...))` avec
   `set -u` : variable non liée. Assignations séparées.
6. **T09** — `bitnami/kubectl:1.36` n'existe plus sur Docker Hub. Remplacement
   par `alpine/k8s:1.36.2` (kubectl + shell).
7. **T12** — les certificats de 2 jours générés sans EKU empêchaient
   `kubeadm certs renew` (`must specify at least one ExtKeyUsage`). Ajout de
   `extendedKeyUsage=serverAuth`. Retrait d'une course sur la readiness de
   l'apiserver après le renouvellement.
8. **A03** — `topologySpreadConstraints` comptait le domaine du control-plane
   tainté, bloquant le 4e Pod. Ajout de `nodeTaintsPolicy: Honor`.
9. **A12** — `kubeadm init` échouait si containerd n'était pas actif ; le join
   worker courait avant le socket CRI ; `cilium install` échoue quand le
   release existe. Ajout de `systemctl enable --now containerd`, attente du
   socket CRI, retry du join et fallback `cilium upgrade`.
10. **N06** — Cilium n'applique pas `ipBlock` aux IP de Pods ni aux entités
    hôte (NodePort). L'exercice a été recentré sur un `ipBlock` vers des IP
    externes (`1.1.1.1` autorisé, `1.0.0.1` refusé), avec `nc` pour ne pas
    suivre la redirection HTTPS.
11. **N07** — le jsonpath des hostnames utilisait `{.}` dans un `range` et
    renvoyait une chaîne vide. Corrigé en `{.spec.hostnames[*]}`.
12. **N10** — le validateur interrogeait le Service `db` sur le port 80 au lieu
    de 5432. Corrigé.
13. **N12** — `cilium install` échoue quand le release existe encore ; le
    reset pouvait laisser le CNI cassé. Fallback `cilium upgrade` ajouté au
    setup et au reset ; README/solution corrigés.
14. **ME01** — le chemin du kubeconfig cassé est
    `/etc/kubernetes/nonexistent-scheduler.conf` (et non `.broken`) ; corrigé
    dans la solution. Le reset bloquait plusieurs minutes sur un PVC Pending
    avec finalizer `pvc-protection` ; les finalizers sont retirés et les cinq
    namespaces supprimés en parallèle (reset ~50 s).
15. **ExamUI** — l'interface ne découvrait que `series-[a-z]/question.md`.
    Adaptation aux quatre répertoires thématiques et à `README.md`, avec les
    commandes `cat README.md` / `bash reset.sh`.

## Limites et écarts assumés

- **A11 ne downgrade pas.** Le cluster de test est resté en v1.37.0 après la
  validation. Le README le documente : reconstruire le lab Vagrant pour
  revenir en v1.36.x, ou lancer A11 en dernier. A12 attend un cluster
  v1.36.7.
- **A12 détruit le cluster.** C'est l'objectif de l'exercice ; `reset.sh`
  reconstruit un cluster 3 nœuds fonctionnel (testé).
- **Téléchargements d'images.** Lors de l'upgrade A11, les nœuds workers ont
  subi des timeouts réseau vers `registry.k8s.io` (CoreDNS/kube-proxy) ; les
  images ont été récupérées/cacheées et la validation a réussi. Ce n'est pas un
  défaut des labs, mais un environnement réseau capricieux.
- **Gateway API** : sans contrôleur, N07 valide la structure de l'HTTPRoute.
- **N06** nécessite un accès Internet sortant vers `1.1.1.1:80` et
  `1.0.0.1:80`.
- **N08, N12 et ME01** sont `kubeadm-VMs` ; ils ne fonctionnent pas sur un
  Killercoda mono-nœud.
- **Add-ons partagés** : ingress-nginx, MetalLB, CRDs Gateway API et
  local-path restent installés après `reset.sh`.

## Vérifications finales

- `bash -n` sur tous les scripts : OK.
- Tous les scripts `setup.sh`/`validate.sh`/`reset.sh` sont exécutables.
- Chaque unité contient exactement `README.md`, `setup.sh`, `validate.sh`,
  `reset.sh`, `solution.md`.
- Les validations ont été exécutées sur le cluster réel, pas seulement
  analysées statiquement.
