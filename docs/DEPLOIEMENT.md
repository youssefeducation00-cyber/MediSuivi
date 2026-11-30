# Déploiement et exploitation de MediSuivi

Ce lot prépare une installation Linux avec Docker Compose : Flutter Web et API
sur le même domaine HTTPS, Django ASGI, PostgreSQL, Redis et antivirus ClamAV.
Il ne met pas le projet en ligne à lui seul. Les données locales ne sont pas
transférées et aucun compte personnel n'est modifié par cette préparation.

## Préparer les paramètres

1. Prévoir un serveur Linux avec Docker Compose, un domaine pointant vers ce
   serveur, les ports 80/443 ouverts et suffisamment de mémoire pour ClamAV
   (prévoir au moins 4 Go pour l'ensemble, à adapter aux charges réelles).
2. Copier `deploy/.env.example` en `deploy/.env`. Renseigner le domaine sans
   protocole ni chemin, un secret Django aléatoire d'au moins 50 caractères,
   deux mots de passe PostgreSQL distincts (application et administrateur) et
   les paramètres SMTP réels.
   Pour générer chacun des secrets :

   ```powershell
   backend/.venv/Scripts/python.exe -c "import secrets; print(secrets.token_urlsafe(64))"
   ```

   Cette commande affiche un nouveau secret, jamais un secret du compte existant.
   Ne pas le copier dans Git ou un rapport. Utiliser des caractères URL-safe pour
   le mot de passe PostgreSQL de ce fichier Compose.
3. Construire le frontend depuis la racine :

   ```powershell
   flutter build web --release --no-wasm-dry-run --dart-define=DEMO_MODE=false
   ```

   En Web release, l'API par défaut est `https://votre-domaine/api/v1/`.
   Android/iOS nécessitent explicitement
   `--dart-define=API_BASE_URL=https://votre-domaine/api/v1/`. Une URL HTTP est
   refusée par le client release. L'exception HTTP locale reste en développement.

## Démarrer sur le serveur

Transférer le code et `build/web`, puis exécuter depuis la racine :

```sh
docker compose --env-file deploy/.env -f deploy/compose.yaml config --quiet
docker compose --env-file deploy/.env -f deploy/compose.yaml up -d --build
docker compose --env-file deploy/.env -f deploy/compose.yaml ps
```

La tâche `migrate` exécute les contrôles de sécurité Django, applique les
migrations et collecte les fichiers statiques avant le lancement de l'API.
En cas d'échec, l'API ne démarre pas. Caddy obtient le certificat TLS et redirige
HTTP vers HTTPS. L'initialisation et la mise à jour des signatures ClamAV peuvent
prendre plusieurs minutes ; la disponibilité reste négative jusque-là.

Créer l'administrateur explicitement, sans compte ou mot de passe prédéfini :

```sh
docker compose --env-file deploy/.env -f deploy/compose.yaml exec api python manage.py createsuperuser
```

## Stockage et accès

- PostgreSQL, fichiers privés, fichiers statiques et certificats ont des volumes
  persistants distincts. PostgreSQL, Redis, ClamAV et l'API n'exposent aucun port
  sur l'hôte. Seul le proxy est publié.
- À la première initialisation du volume, un rôle PostgreSQL applicatif distinct
  est créé sans droits superutilisateur, création de bases ou création de rôles.
  Il est propriétaire de sa seule base pour appliquer les migrations Django.
  Le mot de passe d'administration n'est pas transmis à l'API. Le script
  d'initialisation ne modifie pas un volume existant ; les installations déjà
  présentes nécessitent une vérification explicite des rôles avant migration.
- Les fichiers privés ne sont jamais montés dans le serveur Web. Leur accès
  continue de passer par les autorisations Django. Les sauvegardes et secrets
  locaux sont exclus de l'image Docker.
- L'API s'exécute sans root, sans capacités Linux et avec un système de fichiers
  en lecture seule, à l'exception des volumes de données et du répertoire
  temporaire limité. Le code appartient à root dans l'image.
- Le cache partagé Redis porte les limites de tentatives de tous les workers.
  Le proxy remplace les en-têtes d'adresse client ; l'API fait confiance à ce
  proxy uniquement parce que son port reste privé. Ne pas publier le port 8000,
  ni placer un autre service non fiable sur le réseau du proxy.
- Les nouveaux PDF/JPEG/PNG sont contrôlés par signature et par ClamAV, y compris
  les documents encodés dans le dossier JSON. Un résultat positif est refusé ;
  un analyseur indisponible provoque une erreur 503 permettant de réessayer.
  Un résultat sain est mémorisé une heure par empreinte SHA-256. Cela ne certifie
  pas l'innocuité d'un fichier et ne rescane pas rétroactivement tous les anciens
  fichiers déjà conservés. Le développement sans ClamAV conserve les contrôles
  de taille et de signature.
- Le profil production refuse DEBUG, les secrets faibles, les hôtes génériques,
  les origines HTTP, un backend email de démonstration, l'absence de Redis ou
  l'absence de configuration ClamAV.
- PostgreSQL et l'analyseur utilisent un réseau Docker privé. Le chiffrement TLS
  PostgreSQL est désactivé explicitement pour cette liaison interne. Pour une
  base distante, activer `DATABASE_SSL_REQUIRE=True`, utiliser
  `DATABASE_SSL_MODE=verify-full` et renseigner `DATABASE_SSL_ROOT_CERT` avec le
  certificat d'autorité monté sur le serveur. `verify-full` est le défaut hors
  développement lorsque TLS est activé.
- Les volumes Docker ne constituent pas un chiffrement au repos. Activer le
  chiffrement des disques chez l'hébergeur et protéger ses clés séparément.

## Supervision, sauvegarde et conservation

`/health/live/` indique seulement que Django répond. Le contrôle Docker interne
`/health/ready/` vérifie PostgreSQL, l'absence de migrations manquantes, Redis et
la réponse de ClamAV. Cette seconde route est masquée au public par Caddy.
Ni les URL de connexion ni les erreurs internes ne figurent dans les réponses.
Docker signale l'état `unhealthy` mais ne redémarre pas automatiquement un
processus simplement parce que sa sonde échoue : raccorder une alerte externe.

Les commandes de sauvegarde chiffrée et de purge existent déjà :

```sh
# Exemple : monter une clé protégée séparément, accessible à l'UID 10001.
docker compose --env-file deploy/.env -f deploy/compose.yaml run --rm --no-deps -v /chemin/protege:/run/keys:ro api python manage.py backup_medisuivi --key-file /run/keys/backup.key --output /app/.local/backups/DATE.msbackup
docker compose --env-file deploy/.env -f deploy/compose.yaml run --rm --no-deps -v /chemin/protege:/run/keys:ro api python manage.py backup_medisuivi --key-file /run/keys/backup.key --verify /app/.local/backups/DATE.msbackup

# Simulation sans suppression ; ajouter --execute seulement pour appliquer
# la politique de conservation existante aux comptes effectivement échus.
docker compose --env-file deploy/.env -f deploy/compose.yaml exec api python manage.py purge_expired_accounts
```

Créer la clé au préalable avec l'outil de sauvegarde et `--create-key` dans un
emplacement protégé ; il refuse de remplacer une clé existante. Planifier ces
opérations avec l'ordonnanceur de l'hébergeur et superviser leurs codes de retour.
Conserver les copies hors du serveur et la clé hors des archives. L'outil de
prototype est limité à 128 Mio : au-delà, prévoir une sauvegarde PostgreSQL et
du stockage privé adaptée, chiffrée et restaurée sur un environnement isolé.
Aucune purge, sauvegarde de production ou tâche permanente n'est lancée par ce lot.
Ne pas utiliser `docker compose down -v` sur une installation à conserver :
cette option supprime les volumes.

## Vérifications avant ouverture réelle

Vérifier sur le serveur le certificat, l'envoi SMTP avec son propre compte de
test, la connexion et la reconnexion, la persistance après redémarrage, les
trois rôles, la révocation et le refus des documents non autorisés. Tester
l'antivirus avec un fichier de test reconnu dans un environnement isolé et
vérifier qu'une panne interdit l'import. Faire un exercice de restauration.
Les essais natifs, la vérification des professionnels, la validation clinique
et les décisions relatives aux données réelles restent des vérifications humaines.

Références utilisées pour les configurations :
[déploiement Django](https://docs.djangoproject.com/en/5.2/howto/deployment/checklist/),
[proxy HTTPS Django](https://docs.djangoproject.com/en/5.2/ref/settings/#secure-proxy-ssl-header),
[routage Caddy](https://caddyserver.com/docs/caddyfile/patterns),
[protocole antivirus ClamAV](https://docs.clamav.net/manual/Usage/ClamdProtocol.html).
