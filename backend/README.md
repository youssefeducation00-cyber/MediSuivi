# Backend MediSuivi

Mise ? jour du 17 novembre 2026 : [bilan actuel](../docs/AMELIORATIONS_2026_11_17.md) ? gestion du compte et de ses donn?es, purge ? ?ch?ance et notifications lues/non lues. Recette PostgreSQL : 94 tests r?ussis, avec les parcours HTTP Flutter. Les comptes rendus plus anciens ci-dessous restent historiques.

Backend Python 3.13, Django 5.2 LTS, Django REST Framework, PostgreSQL, API REST
et JWT. Flutter utilise l'authentification, le dossier patient et le circuit réel
de questions/modération/validation médicale/FAQ. Les collections du dossier sont
sauvegardées par compte ; seules les pièces explicitement choisies sont copiées
dans le contexte autorisé d'une demande. Voir la [matrice de conformité](../CONFORMITE.md)
et le [guide de soutenance](../docs/SOUTENANCE.md) pour l'état actuel et les limites.

Analyse : [docs/FRONTEND_ANALYSIS.md](docs/FRONTEND_ANALYSIS.md).
Endpoints et exemples : [docs/API.md](docs/API.md).
Intégration des écrans Flutter : [guide de connexion](../AUTH_INTEGRATION.md).
Schéma exporté : [openapi.yaml](openapi.yaml).
Vérification : [docs/VALIDATION.md](docs/VALIDATION.md) — 44 tests réussis sur
PostgreSQL, migrations appliquées et schéma OpenAPI validé sans avertissement.
Audit du 12 octobre : [docs/AUDIT.md](docs/AUDIT.md).

## Installation Windows / PowerShell

Sur ce poste, une base de développement persistante est configurée.
Voir [le guide local](docs/LOCAL_SETUP.md) pour démarrer et arrêter le backend,
consulter les URL et créer son administrateur. Les instructions ci-dessous
restent celles d'une installation manuelle sur un nouveau poste.

Depuis le dossier `backend` :

```powershell
py -m venv .venv
.venv/Scripts/python.exe -m pip install -r requirements-lock.txt
Copy-Item .env.example .env
.venv/Scripts/python.exe -c "import secrets; print(secrets.token_urlsafe(48))"
```

Copier la clé générée dans `DJANGO_SECRET_KEY` du fichier `.env`.
Renseigner `DATABASE_URL` avec les identifiants PostgreSQL locaux. Le mot de passe
doit être encodé dans l'URL s'il contient des caractères réservés. Ne jamais
committer `.env`. La configuration normale exige PostgreSQL et ne bascule pas
silencieusement vers SQLite.

Avec Docker Desktop installé, une alternative est :

```powershell
# Renseigner POSTGRES_PASSWORD dans .env et utiliser le même mot de passe dans DATABASE_URL.
docker compose up -d db
.venv/Scripts/python.exe manage.py migrate
.venv/Scripts/python.exe manage.py createsuperuser
.venv/Scripts/python.exe manage.py runserver 127.0.0.1:8000
```

Avec un PostgreSQL existant : créer une base et un utilisateur dédiés, donner au
compte la propriété de la base puis exécuter les trois commandes Django ci-dessus.
Les migrations ajoutent les trois maladies et sept indicateurs du frontend.
Aucun compte fictif, secret ou contenu médical de démonstration n'est ajouté.

`tools/test_postgres.py` crée uniquement une base de test temporaire.
`tools/local_backend.py` réutilise les mêmes binaires dans un cluster de
développement distinct et persistant ; aucun service permanent n'est installé.

## Email et comptes

Configurer SMTP dans `.env` pour les codes de vérification, réinitialisation et
second facteur. En développement local uniquement, on peut choisir
`EMAIL_BACKEND=django.core.mail.backends.console.EmailBackend` : les codes seront
alors imprimés dans le terminal, sans envoi réel. Ne pas utiliser ce mode pour une
session réelle ni présenter le code à l'utilisateur comme un second facteur envoyé.

L'inscription patient crée un compte inactif jusqu'à la vérification email.
L'inscription professionnelle crée un spécialiste inactif ; après vérification
email, un administrateur contrôle ses justificatifs puis coche
`professional_verified` et `is_active` dans `/admin/`.
Le numéro professionnel est enregistré ; le téléversement de justificatifs
professionnels reste une intégration distincte. Les comptes modérateurs sont
créés par l'administration, avec email vérifié. Leur connexion exige un code
email à usage unique. Les challenges expirent après 10 minutes et 5 essais.

L'administrateur est un compte de gestion Django ; son drapeau `is_superuser`
ne transforme pas automatiquement son rôle en modérateur ou spécialiste API.
JWT utilise le rôle enregistré en base, pas un rôle fourni par Flutter.

## Tests et contrôles

```powershell
# Tests rapides : base SQLite en mémoire, uniquement dans les settings de test.
.venv/Scripts/python.exe manage.py test tests --settings=config.test_settings

# PostgreSQL Windows isolé : téléchargement EDB, migrations, tests, arrêt du serveur.
.venv/Scripts/python.exe tools/test_postgres.py

# Avec une base PostgreSQL de test configurée dans l'environnement :
# Le compte de test doit avoir CREATEDB. Ne pas utiliser les identifiants production.
.venv/Scripts/python.exe manage.py test tests --settings=config.postgres_test_settings

.venv/Scripts/python.exe manage.py check
.venv/Scripts/python.exe manage.py makemigrations --check --dry-run
.venv/Scripts/python.exe manage.py spectacular --file openapi.yaml --validate --fail-on-warn
```

Les tests couvrent les rôles, JWT/second facteur, codes à usage unique, isolement
entre patients, champs privilégiés, pièces jointes, validations de mesures,
révocation, visibilité des brouillons, version exacte, réaffectation, clôture,
publication séparée de FAQ et documents privés. Le test concurrent nécessite
PostgreSQL ; il est explicitement ignoré sous SQLite.

## Choix métier et limites

- Le spécialiste valide la réponse médicale ; le modérateur trie et attribue.
  Cette règle vient du frontend et de `CONFORMITE.md`.
- Toute nouvelle version ou traduction invalide l'ancienne approbation.
  Les révisions restent conservées, mais seul le texte courant validé est exposé.
- L'accès spécialiste porte uniquement sur les éléments joints à une demande
  attribuée avec consentement actif. Aucun accès global au dossier patient.
- Mesures immuables via l'API ; pas de mélange/conversion automatique d'unités.
  Les valeurs positives et compteurs sont validés, sans diagnostic ni seuil clinique.
- Les documents ne sont pas servis par `MEDIA_URL`. Leur téléchargement exige
  une autorisation. Les fichiers sont limités à 10 Mo, PDF/JPEG/PNG, avec contrôle
  d'extension et signature ; l'antivirus est une intégration supplémentaire.
- Les rappels sont enregistrés ; les notifications OS/push ne sont pas envoyées.
- Pas de fournisseur IA connecté. Une réponse directe reste possible sans IA.
  L'extraction de documents, les passkeys, SMS et la synchronisation hors ligne
  seront des étapes séparées.
- L'anonymisation FAQ exige une attestation humaine et rejette certains
  identifiants détectables. La détection ne garantit pas une anonymisation complète.
  Une FAQ réellement anonymisée déjà publiée reste publique après la révocation
  du partage de la question privée. Les propositions non publiées ne peuvent plus
  être publiées après révocation. La date de revue masque les publications échues.
- Déconnexion : blacklist du refresh ; un access déjà émis reste valable jusqu'à
  son expiration (10 min), sauf compte désactivé ou mot de passe modifié.

## Déploiement ultérieur

Le projet n'est pas déployé. Utiliser un serveur WSGI/ASGI adapté, HTTPS,
`DJANGO_DEBUG=False`, hôtes/origines explicites, SMTP réel et PostgreSQL protégé.
La configuration exige SSL PostgreSQL hors debug, sauf override explicite pour un
réseau local sécurisé. Prévoir stockage privé protégé, sauvegardes, chiffrement
au repos, journalisation d'exploitation et revue des permissions avant les
données réelles. Le cache mémoire fournit un throttling par processus ; utiliser
un cache partagé et une limitation au proxy pour plusieurs workers.

Documentation des dépendances :
[Django 5.2](https://docs.djangoproject.com/en/5.2/releases/5.2/),
[DRF 3.16](https://www.django-rest-framework.org/community/3.16-announcement/),
[Simple JWT](https://django-rest-framework-simplejwt.readthedocs.io/en/latest/settings.html),
[binaires PostgreSQL EDB](https://www.enterprisedb.com/download-postgresql-binaries).
### Traductions MedQuAD

Après `import_medquad`, la commande `manage.py translate_medquad fr` puis
`manage.py translate_medquad ar` ajoute les traductions automatiques aux fiches
existantes. Elle utilise Argos Translate et les modèles directs anglais vers
français et anglais vers arabe installés dans l’environnement de traduction.
Elle peut reprendre après une interruption. L’API sert les textes enregistrés
dans PostgreSQL et fonctionne sans le moteur de traduction.
