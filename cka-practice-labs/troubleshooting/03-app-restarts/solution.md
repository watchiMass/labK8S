# Solution — Orders API restart loop

> À lire après avoir tenté l'exercice.

## Symptôme

Le Pod du Deployment `orders-api` (namespace `cka-t03`) redémarre en boucle :
`kubectl get pods` affiche des redémarrages croissants et l'état
`CrashLoopBackOff`. Le Deployment n'a aucun réplica prêt, alors que le Pod est
bien planifié et que l'image `busybox:1.36` est disponible.

## Diagnostic

### 1. Lire les logs du conteneur

```bash
kubectl -n cka-t03 get pods
kubectl -n cka-t03 logs deployment/orders-api
kubectl -n cka-t03 logs deployment/orders-api --previous
```

La sortie montre immédiatement :

```text
ERROR: /etc/orders/app.conf is missing
```

Le script démarre, ne trouve pas le fichier attendu, affiche l'erreur et sort
avec le code 1. Comme `restartPolicy` vaut `Always` (valeur par défaut d'un
Pod de Deployment), kubelet redémarre le conteneur, qui échoue à nouveau : le
délai de backoff augmente progressivement jusqu'à `CrashLoopBackOff`.

### 2. Comprendre le montage du volume

```bash
kubectl -n cka-t03 describe deployment orders-api
kubectl -n cka-t03 get pod -l app=orders-api \
  -o jsonpath='{.items[0].spec.containers[0].volumeMounts}'; echo
kubectl -n cka-t03 get configmap orders-config -o yaml
```

On constate :

- le ConfigMap `orders-config` est monté **en entier** sur `/etc/orders` ;
- la commande teste `/etc/orders/app.conf` ;
- le ConfigMap ne contient qu'une clé : `application.conf`.

Lorsqu'un ConfigMap est monté comme volume, **chaque clé devient un fichier du
même nom** dans le répertoire de montage. Ici le fichier réellement créé est
`/etc/orders/application.conf`. Le fichier `/etc/orders/app.conf` n'existe donc
pas, d'où l'échec du `test -f`.

Le contenu du ConfigMap est correct (`application.conf: mode=production`) et
l'énoncé interdit de le modifier. Le problème est dans le Deployment : le nom
attendu (`app.conf`) ne correspond pas à la clé (`application.conf`).

## Correction

Deux corrections valides, à appliquer au Deployment uniquement.

### Option A — adapter la commande au nom réel du fichier

```bash
kubectl -n cka-t03 edit deployment orders-api
```

Remplacer `app.conf` par `application.conf` dans la commande :

```yaml
          command:
            - sh
            - -c
            - |
              test -f /etc/orders/application.conf || { echo "ERROR: /etc/orders/application.conf is missing"; exit 1; }
              echo "orders-api started"
              exec sleep 3600
```

### Option B — projeter la clé sous le nom attendu

Conserver la commande d'origine et ajouter une entrée `items` au volume, qui
renomme la clé `application.conf` en fichier `app.conf` :

```yaml
      volumes:
        - name: config
          configMap:
            name: orders-config
            items:
              - key: application.conf
                path: app.conf
```

Le montage reste sur `/etc/orders`, et `/etc/orders/app.conf` existe alors.
Attention : dès qu'on utilise `items`, seules les clés listées sont projetées ;
c'est ici sans conséquence car le ConfigMap n'a qu'une clé.

Toute modification du `spec.template` déclenche un nouveau ReplicaSet et un
rollout automatique ; l'ancien Pod en échec est remplacé.

## Vérification

```bash
kubectl -n cka-t03 rollout status deployment/orders-api
kubectl -n cka-t03 get pods
kubectl -n cka-t03 logs deployment/orders-api
bash validate.sh
```

Résultat attendu :

- le Deployment affiche `1/1` réplica prêt ;
- le Pod est `Running` et `Ready` ;
- les logs contiennent `orders-api started` ;
- aucun Pod n'est en `CrashLoopBackOff` ;
- le ConfigMap `orders-config` n'a pas changé
  (`application.conf` = `mode=production`).

## Pourquoi c'est réaliste

- Le montage d'un ConfigMap/Secret en volume projette les clés comme des
  fichiers : renommer une clé ou s'attendre à un autre nom de fichier est une
  erreur très fréquente lors d'une migration de configuration.
- Le code applicatif échoue au démarrage avec un message explicite, mais le
  symptôme visible côté Kubernetes (`CrashLoopBackOff`) ne dit rien du nom de
  fichier : il faut lire les logs.
- Les deux corrections illustrent deux approches courantes : adapter le
  consommateur, ou adapter la projection via `items` sans toucher au
  ConfigMap — ce qui est souvent imposé quand la configuration est partagée
  entre plusieurs applications.
