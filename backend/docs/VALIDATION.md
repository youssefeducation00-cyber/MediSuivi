# Vérification du backend — 9 octobre 2026

## Mise à jour — 12 octobre 2026

Après l'audit et les corrections décrites dans [AUDIT.md](AUDIT.md) :

- **44 tests réussis sur PostgreSQL 17.11**, aucun ignoré (3,438 secondes).
- Deux tests concurrents : validation médicale et rotation JWT ; une seule
  opération concurrente sur la même version/refresh réussit.
- Toutes les migrations appliquées sur une base vide, serveur temporaire arrêté.
- OpenAPI régénéré et validé avec `--fail-on-warn` : aucun avertissement.
- Contrôle des migrations : aucun changement manquant.
- `flutter analyze` : aucun problème détecté.
- `flutter test --no-pub` : **26 tests réussis**.
- Aucun changement du design Flutter ni connexion globale au serveur.

Les résultats ci-dessous conservent la vérification initiale du 9 octobre.

## Résultats

- PostgreSQL 17.11, cluster temporaire isolé dans `.tools/`, écoute limitée à
  `127.0.0.1`, mot de passe aléatoire généré à l'exécution, aucun service installé.
- Toutes les migrations appliquées à une base vide avec succès, y compris
  utilisateur personnalisé, blacklist JWT et catalogue FR/AR.
- `manage.py test tests --settings=config.postgres_test_settings` :
  **32 tests, tous réussis**, aucun ignoré, 2,365 secondes de tests.
- Deux validations simultanées d'une même révision sur deux connexions
  PostgreSQL : une seule réussit et un seul événement de validation est créé.
- Schéma OpenAPI : validation avec `--fail-on-warn`, code retour 0,
  aucun avertissement ni erreur.
- `makemigrations --check --dry-run` : aucun changement manquant.
- `manage.py check` : aucune erreur de configuration.
- Compilation Python des applications, settings, tests et outils : succès.
- Serveur PostgreSQL temporaire arrêté après les tests.

Versions principales installées : Django 5.2.18, DRF 3.16.1,
Simple JWT 5.5.1, psycopg 3.3.6. Le fichier `requirements-lock.txt` fixe
toutes les versions installées nécessaires au backend.

## Périmètre

Les tests utilisent des comptes et fichiers fictifs. Les emails sont capturés par
le backend email mémoire de Django ; aucun message réel n'a été envoyé.
Les tests ne vérifient pas un fournisseur SMTP réel, une infrastructure de
production, des push mobiles, un fournisseur IA ou une synchronisation Flutter.

La configuration de développement `.env` reste à renseigner par l'utilisateur.
L'API n'est pas déployée et aucun serveur permanent n'a été laissé en marche.
Le frontend n'a pas été modifié ni connecté. Les binaires PostgreSQL et bases
temporaires sont ignorés par `backend/.gitignore`.

Pour reproduire la vérification Windows :

```powershell
cd backend
.venv/Scripts/python.exe tools/test_postgres.py
```
