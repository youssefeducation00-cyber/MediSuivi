# Guide de soutenance et recette — MediSuivi V1.1

Ce guide sert à montrer des fonctions réelles, leurs preuves et leurs limites.
Les comptes et contenus de démonstration sont fictifs. Aucune note ni validation
médicale ne peut être garantie par le code seul.

Le jeu fictif a déjà été préparé sur ce poste. Sur un autre poste, utiliser la
commande ci-dessous. Sur celui-ci, conserver le fichier d'identifiants existant :
la commande refusera de le remplacer. Résultats détaillés : [rapport de recette](RECETTE_CONFORMITE.md).

## 1. Préparer une démonstration reproductible

Dans un terminal à la racine du projet :

```powershell
powershell -ExecutionPolicy Bypass -File tools/start_backend.ps1
```

Choisir la configuration VS Code « MediSuivi Web + Django local ». Elle fixe le
port et l'origine du navigateur pour retrouver le même stockage. Le mode normal
utilise Django ; `DEMO_MODE=true` réserve le fonctionnement local historique.

Pour ajouter un jeu de soutenance, uniquement dans la base de développement :

```powershell
cd backend
.venv/Scripts/python.exe manage.py seed_defense_demo --confirm-local
```

La commande exige DEBUG, crée un patient, un modérateur et deux médecins fictifs,
21 mesures des trois pathologies, un traitement fictif, un rappel et une question.
Elle refuse de remplacer des comptes ou un fichier d'identifiants existants.
Les identifiants sont dans `.local/defense-demo-accounts.json`, ignoré par Git.
Ne pas projeter ce fichier pendant la soutenance. Le dossier personnel existant
de l'utilisateur n'est pas modifié par la création des comptes fictifs.

En local, le second facteur du modérateur est lu dans le journal de développement
si l'email console est configuré. Expliquer ce mode sans le présenter comme un
email/SMS effectivement reçu. SMTP réel reste une configuration distincte.

## 2. Scénario de démonstration en dix minutes

Utiliser des profils de navigateur distincts pour les rôles, ou se déconnecter
avant chaque changement de compte. Éviter plusieurs comptes partageant le même
stockage de navigateur.

| Étape | Action à montrer | Résultat attendu |
|---|---|---|
| 1 | Connexion patient, ouverture du profil et des trois suivis | Données fictives, unités, dates et compteurs cohérents |
| 2 | Ajouter une mesure puis recharger/reconnecter le compte | La mesure est récupérée depuis le dossier serveur |
| 3 | Préparer une question, choisir une seule mesure, éventuellement un fichier fictif, puis consentir | Demande réellement créée ; aucune autre mesure n'est partagée |
| 4 | Connexion modérateur avec le second facteur | File réelle ; question/statut visibles, aucune pièce médicale ni réponse privée |
| 5 | Demander une précision ou affecter à un médecin disponible | Journal horodaté ; notification interne patient ; annuaire vérifié |
| 6 | Connexion du médecin affecté et ouverture du contexte | Seules les pièces explicitement sélectionnées sont accessibles |
| 7 | Enregistrer une réponse fictive, sans encore valider | Le patient ne voit aucune réponse médicale ; démontrer ensuite la validation exacte |
| 8 | Modifier la réponse ou saisir une traduction, enregistrer sans valider | L'approbation précédente disparaît ; une nouvelle validation est nécessaire |
| 9 | Préparer une FAQ générale avec anonymisation, puis la faire valider par le médecin | Publication séparée ; recherche par maladie, langue et synonyme validé |
| 10 | Révoquer le consentement côté patient puis actualiser chez le médecin | Contexte et nouveaux téléchargements refusés ; autre médecin également refusé |

La traduction IA ne doit être montrée comme active que si le fournisseur est
configuré et que l'essai a réellement réussi. Sinon, montrer la réponse directe
et les tests qui simulent une panne IA : c'est un critère explicite du cahier des
charges. Ne pas transformer une simulation en résultat fournisseur réel.

## 3. Exécuter les preuves automatiques

```powershell
flutter analyze
flutter test
flutter test tool/connected_gallery_test.dart
flutter build web --debug --no-wasm-dry-run --dart-define=DEMO_MODE=false
```

Depuis `backend`, test rapide sans accès à la base de développement :

```powershell
.venv/Scripts/python.exe manage.py test tests --settings=config.test_settings
```

Recette PostgreSQL isolée, y compris les vrais appels HTTP des clients Flutter :

```powershell
$env:RUN_FLUTTER_AUTH_SMOKE='1'
$env:RUN_FLUTTER_WORKFLOW_SMOKE='1'
.venv/Scripts/python.exe tools/test_postgres.py
```

Le script crée un cluster de test distinct et l'arrête ensuite. Les comptes
temporaires, mots de passe, codes et JWT de ces tests ne doivent pas être copiés
dans le rapport. Les tests optionnels ignorés par `flutter test` ordinaire sont
exécutés par le lanceur HTTP ou avec leur configuration dédiée.

## 4. Sauvegarde chiffrée du prototype

Créer la clé sur un emplacement protégé et la conserver séparément de l'archive :

```powershell
.venv/Scripts/python.exe manage.py backup_medisuivi --key-file .local/keys/backup.key --create-key --output .local/backups/soutenance.msbackup
.venv/Scripts/python.exe manage.py backup_medisuivi --key-file .local/keys/backup.key --verify .local/backups/soutenance.msbackup
```

La seconde commande déchiffre et vérifie en mémoire sans restaurer ni remplacer
les données. Les sauvegardes couvrent la base métier et les fichiers privés,
excluent les sessions/JWT/challenges et ne sont pas déposées en clair. L'outil
refuse l'écrasement d'une clé/archive et les fichiers privés manquants. Une
restauration de fixture est testée en base isolée ; une procédure d'exploitation
sur une base vierge et la gestion des clés restent à valider pour la production.

## 5. Configurer la traduction facultative

Dans l'environnement du backend, définir `MEDISUIVI_AI_API_KEY` et
`MEDISUIVI_AI_MODEL`, puis redémarrer Django. Ne jamais mettre la clé dans Flutter,
Git, un rapport ou une capture. Le modèle doit être choisi parmi ceux auxquels
le compte opérateur a accès ; aucun modèle ni budget payant n'est imposé.

La requête est envoyée à l'API Responses d'OpenAI avec `store=false`. Seul le
texte anonymisé sélectionné par le médecin est transmis ; le dossier et les
pièces jointes ne sont pas envoyés. Le patient doit avoir donné son consentement
IA distinct, et le médecin doit confirmer l'anonymisation. Une proposition doit
encore être corrigée, enregistrée et validée avant tout affichage au patient.
Les conditions de traitement/rétention du fournisseur et le cadre juridique
restent à examiner avant des données réelles.

## 6. Préparer les questions du jury

- **Pourquoi une validation humaine ?** L'IA propose ; seul le médecin vérifie et approuve une révision exacte.
- **Pourquoi des instantanés ?** Une modification ultérieure du dossier ne partage pas implicitement de nouvelles données avec le spécialiste.
- **Qui décide des droits ?** Le serveur, à partir du compte authentifié, de l'affectation et du consentement.
- **Que se passe-t-il si le réseau coupe ?** La demande garde une clé de reprise ; aucun succès n'est annoncé avant la réponse du serveur. Une nouvelle tentative identique ne crée pas un doublon.
- **Quelles limites sont assumées ?** Alertes système de rappel non intégrées, configuration de production et chiffrement des volumes à réaliser, pas de diagnostic/prescription automatique, relecture clinique réelle nécessaire.
- **La FAQ est-elle une copie de conversations privées ?** Non : contenu général rédigé séparément, anonymisation et publication médicale explicites.

## 7. Travail terrain à compléter honnêtement

Le cahier demande une synthèse d'entretiens et une validation par un médecin
référent. Aucun entretien ou accord fictif n'est présenté comme réalisé.

Trame proposée pour les utilisateurs :

1. Comment notez-vous actuellement vos mesures et retrouvez-vous vos documents ?
2. Qu'est-ce qui vous gêne le plus dans le suivi quotidien ?
3. Dans quelle langue souhaitez-vous saisir et lire les informations ?
4. Comprenez-vous quelles pièces seront partagées, avec qui, et comment retirer le partage ?
5. Pouvez-vous ajouter une mesure, retrouver un document, configurer un rappel et poser une question sans aide ?

Pour chaque séance réelle, noter la date, le consentement de participation, le
profil anonymisé, les difficultés observées et les changements décidés. Faire
relire au médecin les indicateurs/unités, les libellés, la gestion des situations
urgentes et un échantillon de traductions. Ce travail humain compte autant que
le nombre de fonctions dans une évaluation sérieuse.
