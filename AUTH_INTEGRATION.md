# Authentification Flutter → Django

## Connexion réelle (mode par défaut)

Depuis le 11 novembre 2026, le lancement normal vérifie les comptes auprès de
Django. Un mot de passe incorrect ne permet plus d'entrer. Les erreurs sont
affichées en rouge dans la page et disparaissent à la correction d'un champ.
L'inscription demande une confirmation du mot de passe. Les comptes sont
conservés dans PostgreSQL et peuvent être réutilisés après déconnexion.

Le serveur local doit être démarré avec la commande ci-dessous. Si le serveur
est arrêté, une erreur de connexion s'affiche ; l'application ne bascule pas
silencieusement en démonstration.

## Démonstration locale (option explicite)

Lancer `flutter run -d chrome --dart-define=DEMO_MODE=true`, sans serveur. Les champs email et mot de passe
acceptent des valeurs fictives et restent facultatifs ; aucun code n'est demandé.
Ils simulent une connexion et ne servent pas à contrôler l'accès.
Le mot de passe saisi n'est pas enregistré.

La création du dossier propose nom, email, téléphone et adresse. Depuis l'accueil
patient, « Mon profil » permet de modifier ces informations ainsi que la date de
naissance et le sexe. Le profil est conservé dans le stockage local existant de
l'application, sans base Django. Il s'agit d'un profil de démonstration partagé
sur cet appareil, pas de plusieurs comptes isolés.

Django est actif par défaut ; `--dart-define=DEMO_MODE=false` reste accepté.
Après un changement de mode, arrêter puis relancer Flutter.

## Démarrer sur ce PC

Dans VS Code, sélectionner **MediSuivi Web + Django local** puis lancer F5.
Cette configuration est désormais la première et démarre l'API si nécessaire.
Les codes de vérification de ce lancement automatique sont dans
`backend/.local/django.stdout.log` (fichier local privé, ne pas partager).
L'API reste démarrée après l'arrêt du débogueur Flutter.
L'envoi réel d'emails reste désactivé tant que SMTP n'est pas configuré.

Le lancement manuel en deux terminaux reste possible :

Terminal 1, depuis la racine du projet :

```powershell
cd backend
.venv/Scripts/python.exe tools/local_backend.py serve
```

Terminal 2, depuis la racine du projet :

```powershell
flutter run -d chrome --dart-define=DEMO_MODE=false --web-port=7357 --web-hostname=localhost --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1/
```

Le port Web fixe correspond aux origines CORS autorisées dans le `.env` local.
En développement (`DJANGO_DEBUG=True`), les ports variables de Flutter sont aussi
acceptés pour les seules origines HTTP `localhost`, `127.0.0.1` et `[::1]`.
En production, cette exception est désactivée : seules les origines explicitement
configurées sont autorisées.
Lancer Flutter en mode développement pour ce serveur HTTP local : un build release
exige une API HTTPS. Relancer entièrement Flutter après un changement de `dart-define`.
La configuration VS Code « MediSuivi Web + Django local » utilise les mêmes paramètres.

Si « Connexion au serveur impossible » apparaît alors que l'API répond, vérifier
le port affiché dans l'adresse du navigateur : avant cette correction, un simple
`flutter run` sur un port aléatoire pouvait être bloqué par CORS. Redémarrer Django
après toute modification de sa configuration (le lancement local utilise
`--noreload`), puis réessayer l'inscription. Aucun compte n'est créé par une
requête de navigateur bloquée au stade de préautorisation CORS.

## Essayer un compte patient

1. Choisir l'espace patient puis « Créer un compte ».
2. Renseigner un email et un mot de passe accepté par Django.
3. Lire le code à six chiffres dans le terminal Django : SMTP n'est pas encore configuré.
4. Saisir ce code. Après vérification, la connexion est automatique et le parcours
   du dossier médical commence par le choix des maladies, puis les informations
   générales, les antécédents, les traitements et les documents.
5. Utiliser l'icône de déconnexion pour terminer la session.

Si la vérification a été interrompue, saisir l'email sur la page de connexion puis
« Vérifier mon email » pour demander un nouveau code. Les codes sont temporaires,
à usage unique et soumis à une limitation des essais côté serveur.
« Mot de passe oublié ? » permet de demander puis confirmer un nouveau mot de passe.
Les emails réels et les SMS ne sont pas activés sur ce poste.

Le mot de passe d'inscription reste uniquement en mémoire pendant la vérification
pour établir la session ; il n'est pas enregistré sur l'appareil. Si l'application
a été fermée ou si la connexion automatique échoue après validation du code,
le compte reste vérifié et la page de connexion permet de continuer.
Les informations générales d'un nouveau dossier connecté sont vides : aucune
identité de démonstration n'est préremplie.

## Professionnels

« Demander un accès » transmet le nom, email, mot de passe, spécialité et numéro
professionnel. Après vérification email, le compte reste inactif. Un administrateur
doit contrôler les justificatifs séparément, puis activer le compte et son statut
professionnel dans Django. Le téléversement de justificatifs n'est pas intégré.

Le rôle est récupéré depuis `/auth/me/`, jamais choisi dans le formulaire de connexion.
Un modérateur existant, créé par l'administration avec email vérifié, se connecte
par l'accès professionnel puis saisit son code de second facteur.

## Android et autres environnements

L'URL par défaut en développement est `http://10.0.2.2:8000/api/v1/` pour
l'émulateur Android standard ; ailleurs, `http://127.0.0.1:8000/api/v1/`.
L'hôte `10.0.2.2` est autorisé par Django. Le manifeste Android **debug seulement**
autorise le HTTP local. Le serveur Django peut rester lié à `127.0.0.1` pour cet émulateur.

Un téléphone physique ne peut pas joindre le PC avec `localhost` ou `10.0.2.2`.
Il faut configurer une adresse réseau accessible, l'hôte Django autorisé et le pare-feu,
ou utiliser une API de test hébergée en HTTPS. Cette ouverture réseau n'a pas été effectuée.
L'accès iPhone et les permissions réseau spécifiques restent à vérifier sur un appareil.

Une autre API se configure sans modifier le code :

```powershell
flutter run --dart-define=API_BASE_URL=https://api.exemple.com/api/v1/
```

## Portée de cette étape

- Inscription patient et professionnelle, vérification et renvoi des codes.
- Connexion patient/spécialiste, second facteur modérateur.
- Récupération du mot de passe.
- JWT conservés dans `flutter_secure_storage`, séparés par adresse d'API.
- Restauration de session après contrôle serveur ; aucun accès accordé hors ligne
  lorsque la session ne peut pas être vérifiée au démarrage.
- Renouvellement des JWT à la demande, avec une seule rotation pour des appels simultanés.
- Déconnexion locale immédiate et tentative de révocation serveur. Hors ligne,
  le refresh distant peut rester valide jusqu'à son expiration ; les access déjà émis
  ont une durée de vie limitée côté Django.
- Données médicales locales séparées par compte et par API. Les anciennes données
  de démonstration sont conservées séparément, sans transfert automatique au serveur.

Depuis le 12 novembre 2026, les profils médicaux, maladies, allergies et antécédents
sont enregistrés dans Django et récupérés à la connexion. L'étape du parcours et
les détails du suivi sont aussi enregistrés. Les anciennes données locales du
compte sont importées une fois, en conservant les champs serveur déjà renseignés
et une copie locale de récupération. Les données de démonstration restent séparées.
Une modification concurrente affiche un conflit et demande une reconnexion.
Les mesures, traitements, rappels, documents, questions et FAQ restent locaux.
Les passkeys, notifications système et le fournisseur IA restent des intégrations distinctes.
Le design et les composants existants sont conservés ; les champs et actions nécessaires
à l'authentification email ont été ajoutés. Un écran de récupération utilise les mêmes composants.

Le prototype antérieur reste disponible explicitement :

```powershell
flutter run --dart-define=DEMO_MODE=true
```

Ce mode simule l'authentification et ne doit pas être présenté comme un accès authentifié.

## Vérification

Lot du 11 novembre 2026 : 16 tests d'authentification réussis (erreur rouge,
effacement à la correction, confirmation différente sans appel réseau, adresse
déjà utilisée, inscription/vérification et reconnexion). Les 45 tests
Django/PostgreSQL passent avec `RUN_FLUTTER_AUTH_SMOKE=1`, incluant le client
Flutter contre le vrai serveur HTTP sur une base temporaire. Aucun compte de test
n'est ajouté à la base de développement. Les 5 tests de démonstration passent
avec `DEMO_MODE=true`. Analyse statique et compilation Web réussies.
La suite Flutter par défaut passe 94 tests ; les 5 scénarios de démonstration
et le test HTTP optionnel sont ignorés dans ce lancement, puis vérifiés par
leurs commandes dédiées. Après l'ajout du défilement vers l'erreur, les 16 tests
d'authentification et l'analyse statique ont été relancés avec succès.

Les erreurs sont annoncées aux lecteurs d'écran et le formulaire défile vers
le message pour le rendre visible même après une inscription sur petit écran.

Validation du 4 novembre 2026 : 86 tests Flutter réussis (le test HTTP optionnel
est lancé séparément par Django), analyse sans erreur et compilation Web réussie.
45 tests Django/PostgreSQL réussis avec le test HTTP Flutter activé.
Après les derniers ajustements du stockage de déconnexion et de l'identité
professionnelle, les 16 tests ciblés d'authentification et d'espace médecin passent.
Le précontrôle CORS autorise `http://localhost:7357` et n'autorise pas une origine
étrangère. Aucun compte de test n'est laissé dans la base de développement.
La compilation release a utilisé une URL HTTPS fictive uniquement pour vérifier
la compilation ; elle ne constitue pas une version déployée ou connectée à un hébergement.
Les tests natifs sur un téléphone physique restent à réaliser.

```powershell
flutter analyze
# Tests du client et des parcours d'authentification connectés :
flutter test test/auth_service_test.dart
# Autres tests en mode démonstration :
$demoTests = @(rg --files test -g '*_test.dart' | Where-Object { $_ -notmatch 'auth_service_test.dart' })
flutter test --dart-define=DEMO_MODE=true @demoTests
```

Le test HTTP complet est optionnel dans la suite Flutter ordinaire ; Django le lance
contre son serveur et sa base de test isolée avec des emails temporaires :

```powershell
cd backend
$env:RUN_FLUTTER_AUTH_SMOKE='1'
.venv/Scripts/python.exe tools/test_postgres.py
Remove-Item Env:RUN_FLUTTER_AUTH_SMOKE
```

Le test couvre inscription, code email, JWT, rotation, déconnexion, récupération,
refus du spécialiste non activé et MFA modérateur. Aucun compte de test n'est créé
dans la base de développement persistante et aucun secret n'est écrit dans le code.
