# Backend local Windows

## Après une modification du code ou des migrations

Utiliser depuis la racine du projet :

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/start_backend.ps1
```

Le script redémarre par défaut le serveur Django de **ce projet uniquement**, applique les migrations et recharge les modèles. Cela évite qu’un ancien processus `--noreload` continue à utiliser un schéma antérieur. Il refuse d’arrêter un autre programme occupant le port 8000. L’option `-ReuseRunning` est réservée au cas où l’on souhaite explicitement conserver le processus existant.

`tools/local_backend.py up` peut réutiliser une API déjà lancée ; cette commande seule ne recharge pas son code en mémoire.


## Vérification du 12 novembre 2026

PostgreSQL et Django ont été redémarrés. La connexion à la base persistante
fonctionne ; toutes les migrations sont appliquées. Les contrôles Django et
OpenAPI passent sans erreur.
Les 47 tests passent sur un cluster PostgreSQL isolé, y compris les tests
concurrents et le parcours d'authentification du client Flutter par HTTP
(`RUN_FLUTTER_AUTH_SMOKE=1`), sans test ignoré. Les URL de documentation et
de schéma renvoient 200 ; le profil sans authentification renvoie 401.

Pour démarrer la base et l'API en arrière-plan, depuis `backend` :

```powershell
.venv/Scripts/python.exe tools/local_backend.py up
.venv/Scripts/python.exe tools/local_backend.py status
```

`up` vérifie les migrations et Django avant de lancer l'API, puis attend sa
réponse HTTP. Les journaux sont dans `.local/django.stdout.log` et
`.local/django.stderr.log`. Une nouvelle invocation réutilise l'API si elle
répond déjà. `status` indique séparément l'état PostgreSQL et celui de l'API.
`stop` arrête uniquement PostgreSQL ; pour travailler avec un arrêt interactif
de Django, utiliser `serve` et Ctrl+C. Après redémarrage du PC, relancer `up`
ou `serve`. La connexion PostgreSQL expire après 5 secondes en cas
d'indisponibilité (`DATABASE_CONNECT_TIMEOUT`).

Configuration réalisée le 4 novembre 2026. Flutter n'est pas encore connecté.

Vérifications effectuées : migrations appliquées, `manage.py check` sans erreur,
aucune migration manquante, 44 tests réussis sur un cluster PostgreSQL isolé.
Après arrêt/redémarrage du cluster de développement : catalogue de trois maladies
conservé, aucun utilisateur fictif et rôle applicatif sans privilèges élevés.
Vérification HTTP réelle : documentation et schéma renvoient 200 ; le profil sans
authentification renvoie 401. Django a été arrêté après ces contrôles ; PostgreSQL
reste démarré. La commande `serve` ci-dessous relance l'API dans ton terminal.

## Démarrer

Depuis la racine du projet, dans un terminal PowerShell :

```powershell
cd backend
.venv/Scripts/python.exe tools/local_backend.py serve
```

Cette commande démarre PostgreSQL si nécessaire, puis Django au premier plan.
Documentation API : http://127.0.0.1:8000/api/docs/
Administration : http://127.0.0.1:8000/admin/

Ctrl+C arrête Django. Pour arrêter ensuite PostgreSQL proprement :

```powershell
.venv/Scripts/python.exe tools/local_backend.py stop
```

Après redémarrage du PC, relancer `serve`. Aucun service Windows automatique
n'est installé. Le serveur est accessible uniquement sur ce PC.

## Configuration persistante

- PostgreSQL écoute sur `127.0.0.1:55432` ; Django sur `127.0.0.1:8000`.
- `.env` contient la clé Django et la connexion générées localement.
- `.local/postgres/` conserve les données entre les démarrages.
- `.local/database.json` contient les identifiants techniques locaux.
- `.env` et `.local/` sont exclus de Git : ne pas les partager.
- Le rôle PostgreSQL de Django est propriétaire de sa base, sans privilège
  superutilisateur ni création de bases ou de rôles.
- Les codes email sont affichés dans le terminal Django ; aucun email réel
  n'est envoyé. SMTP reste à renseigner pour l'étape suivante.
- Aucun compte patient, professionnel ou administrateur fictif n'est créé.

Pour créer ton propre administrateur Django, dans un autre terminal :

```powershell
cd backend
.venv/Scripts/python.exe manage.py createsuperuser
```

Les identifiants sont saisis interactivement. Ce compte sert à administrer Django ;
il ne remplace pas les rôles métier et leur vérification.

## Autres commandes

```powershell
.venv/Scripts/python.exe tools/local_backend.py status
.venv/Scripts/python.exe tools/local_backend.py start
.venv/Scripts/python.exe tools/local_backend.py setup
.venv/Scripts/python.exe manage.py check
.venv/Scripts/python.exe manage.py makemigrations --check --dry-run
.venv/Scripts/python.exe tools/test_postgres.py
```

`setup` initialise le cluster si nécessaire, crée la base si absente, génère
`.env` uniquement s'il n'existe pas et applique les migrations. Un `.env`
préexistant sans les identifiants de ce cluster est préservé et provoque un arrêt
explicite : sa base doit être configurée séparément. Ne pas supprimer les fichiers
locaux pour réinitialiser une application contenant des données à conserver.

Les binaires PostgreSQL déjà présents dans `.tools/pgsql/` sont réutilisés.
Le script ne les télécharge pas. Sur un autre poste, installer les dépendances
et PostgreSQL comme indiqué dans le README, ou utiliser Docker Compose.
Les tests PostgreSQL utilisent un cluster distinct, jamais la base de développement.

Cette configuration est réservée au développement. Elle n'est ni un hébergement
public ni un déploiement de production. Pour un téléphone ou émulateur, l'adresse
API et l'accès réseau seront configurés séparément lors de l'intégration Flutter.

Le démarrage et l'arrêt utilisent les outils officiels
[pg_ctl](https://www.postgresql.org/docs/17/app-pg-ctl.html) et
[initdb](https://www.postgresql.org/docs/17/app-initdb.html).
