# Améliorations MediSuivi — 17 novembre 2026

Ce bilan décrit le lot actuel. Les anciens bilans du dépôt sont historiques.

## Fonctionnalités livrées

- **Page « Mes données et ma sécurité »** : informations réelles du compte, version/date de notice acceptée, nombre de demandes partagées. Les exemples fictifs d’accès ne sont plus présentés comme des accès réels.
- **Nouvelle acceptation de notice** : le patient peut accepter la version courante depuis cette page. Le serveur enregistre la date ; une répétition ne modifie pas artificiellement la date initiale.
- **Export personnel JSON** : compte, dossier, collections, mesures, traitements, rappels, questions et réponses validées, ainsi que les fichiers privés enregistrés par l’API documents. Les documents déjà stockés dans les collections conservent leur contenu. Aucun mot de passe, jeton, brouillon privé ou dossier d’un autre patient n’est exporté. Réponse non mise en cache. Les fichiers de l’API documents sont limités à 10 Mio chacun et 64 Mio au total pour cet export.
- **Changement de mot de passe** : vérification du mot de passe actuel, contrôles Django du nouveau mot de passe, révocation des sessions et reconnexion. Les anciens access tokens sont refusés par le contrôle du hash du mot de passe.
- **Suppression du compte** : vérification du mot de passe et saisie explicite `SUPPRIMER`. L’accès est fermé immédiatement ; les partages sont révoqués, les rappels désactivés, les demandes clôturées et le cache courant du compte effacé. Le dossier est archivé jusqu’à l’échéance de quatre ans prévue par le projet. Un compte fermé ne peut pas se reconnecter, même si son seul drapeau `is_active` est recoché par erreur.
- **Révocation globale** : le patient peut révoquer tous ses partages après confirmation. Cela n’efface pas les FAQ déjà publiées et anonymisées.
- **Purge à échéance** : commande `purge_expired_accounts`, simulation par défaut. Après quatre ans, elle efface les données personnelles et médicales des tables métier, collections, pièces partagées et réponses privées. Un compte technique désactivé et des liens techniques sont conservés pour l’intégrité des références ; l’email devient aléatoire et non réutilisable. Les FAQ publiées et anonymisées restent indépendantes du dossier privé. Les fichiers sont supprimés au moyen d’une file persistante, réessayable si le stockage est momentanément indisponible.
- **Gestion des antécédents** : modification et suppression avec confirmation, édition structurée des allergies, chirurgies et antécédents familiaux. Les identifiants serveur sont conservés lors des corrections. Les copies déjà jointes à une question ne sont pas modifiées rétroactivement.
- **Gestion des documents** : suppression du document courant avec confirmation et téléchargement des images enregistrées, en plus des fichiers importés.
- **Notifications internes** : état lu/non lu enregistré par compte, marquage individuel à l’ouverture et marquage groupé. Le serveur refuse les notifications d’un autre patient. Les 200 événements les plus récents sont affichés.
- **Fiabilité** : pagination des demandes ordonnée explicitement, verrouillage limité à la question pour éviter les verrous croisés avec la fermeture de compte, vérification du compte actif après les verrous de dossier et de soumission.
- **Clarté et traduction** : textes de stockage synchronisé et d’assistance IA corrigés, traductions arabes manquantes ajoutées. Les choix de partage et d’IA restent facultatifs et distincts de la notice.

Les abonnements restent reportés conformément à la demande précédente.

## API ajoutée

Toutes les routes ci-dessous exigent un compte patient connecté.

| Route | Méthode | Contenu |
|---|---|---|
| `/api/v1/auth/privacy/` | GET / POST | État réel ; acceptation `{accepted: true, version: ...}` |
| `/api/v1/auth/data-export/` | GET | Export JSON personnel |
| `/api/v1/auth/change-password/` | POST | `current_password`, `new_password` |
| `/api/v1/auth/delete-account/` | POST | `password`, `confirmation: "SUPPRIMER"` |
| `/api/v1/auth/revoke-sharing/` | POST | Révocation globale des demandes du patient |
| `/api/v1/questions/read-notifications/` | POST | `ids` de 1 à 200 notifications du patient |

Les migrations `accounts.0003` et `questions.0003` sont appliquées à la base locale. L’API locale a été redémarrée. Les nouvelles routes privées retournent 401 sans connexion.

## Exploitation de la conservation

Depuis la racine du projet :

```powershell
# Simulation, sans suppression.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/run_retention.ps1

# Application aux seuls comptes effectivement arrivés à échéance.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/run_retention.ps1 -Execute
```

La commande peut être programmée quotidiennement par l’exploitant avec le Planificateur de tâches Windows ou son ordonnanceur de production. **Aucune tâche permanente n’est installée par ce lot.** L’opérateur doit contrôler les échecs et la file de suppression des fichiers.

La purge couvre la base et le stockage applicatif courant. Les sauvegardes, exports téléchargés, journaux externes et copies déjà remises aux destinataires nécessitent leur propre politique de conservation. Le logiciel ne prétend pas effacer une copie extérieure qu’il ne contrôle pas.

## Vérification

Tests significatifs : `backend/tests/test_account_lifecycle.py`, `test/privacy_lifecycle_test.dart`, `test/connected_workflow_test.dart` et parcours HTTP réel `test/live_auth_test.dart`.

La recette vérifie permissions, réauthentification, révocation JWT, absence de fuite entre patients, export des fichiers, fermeture, purge à échéance, simulation sans mutation, reprise des suppressions de fichiers, conservation des FAQ anonymisées, notifications persistantes, édition et suppression du dossier, erreurs de connexion et redirections.

## Ce qui exige encore une intégration ou une décision

- Alertes de rappels par notifications système en arrière-plan, push et essais natifs Android/iOS.
- SMTP réel, justificatifs des professionnels et procédure de contrôle administrative.
- Identité du responsable de traitement, informations d’hébergement, justification de la conservation et formalités CNDP. L’email de contact fourni est affiché ; aucun numéro d’autorisation n’est inventé.
- Planification régulière de la purge, conservation des sauvegardes et supervision de production.
- HTTPS et hébergement de production, chiffrement opérationnel, antivirus des pièces et sauvegardes supervisées.
- Service IA facultatif : reste désactivé sans configuration serveur ; aucun secret n’est ajouté au client.

Ces points ne sont pas déclarés terminés par la recette locale.


## Correction du message « Réponse du serveur illisible »

Un ancien processus Django, chargé avant l’ajout des champs de consentement, pouvait continuer à écrire selon l’ancien modèle après application des migrations. PostgreSQL refusait l’inscription et Django renvoyait une page HTML d’erreur 500.

Le démarrage PowerShell recharge maintenant par défaut le serveur local du projet après vérification de son chemin et de sa commande ; aucun autre programme n’est arrêté. Flutter demande explicitement du JSON et conserve le statut HTTP si une réponse HTML arrive néanmoins : erreur serveur, session expirée, service absent ou limitation des tentatives. Aucun contenu interne de la page d’erreur n’est affiché. Un 401 non JSON déclenche encore correctement le renouvellement de session.

Validation : 32 tests Flutter ciblés réussis ; contrôle de l’API courante avec une requête volontairement invalide, sans création de compte ni envoi d’email, répondant 400 JSON avec validation du consentement. Les identifiants de la capture utilisateur n’ont pas été utilisés.


## Recherche et options personnalisées

Le [bilan des recherches et choix « Autre »](RECHERCHES_CHOIX_2026_11_17.md) décrit le correctif suivant : suggestions d’allergies immédiatement visibles, nom libre obligatoire et accessible, contrôles des autres recherches et formulaires, réponses FAQ tardives écartées, et synchronisation complète des catégories d’antécédents.
