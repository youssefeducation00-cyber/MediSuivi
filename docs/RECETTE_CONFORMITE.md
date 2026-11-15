# Rapport de recette — lot conformité V1.1

Date : 13 novembre 2026. Référence : cahier des charges MediSuivi V1.1,
principalement §§3.1, 3.2, 3.3 et 6.1. Les données des scénarios sont fictives.

## Résultats observés

| Contrôle | Résultat |
|---|---|
| `flutter analyze` | Aucun problème détecté |
| Suite Flutter ordinaire | 139 réussis ; 7 optionnels ignorés dans cette exécution |
| Contrôles ciblés du circuit connecté après le dernier ajustement | 6 réussis |
| PostgreSQL isolé, avec tests HTTP Flutter activés | 77 réussis, aucun ignoré |
| Galerie des nouveaux écrans connectés | 60 configurations sans exception de mise en page : 10 parcours × FR/AR × téléphone/ordinateur/petit écran à 200 % |
| Compilation web debug, mode connecté | Réussie |
| Schéma OpenAPI | Export et validation sans avertissement bloquant |
| Base de développement | Migrations `knowledge.0002` et `questions.0002` appliquées ; serveur redémarré ; documentation API accessible |
| Sauvegarde locale | Archive chiffrée créée et authentifiée ; aucune restauration de la base de développement effectuée |
| Jeu de soutenance | Quatre comptes fictifs et dataset créés par la commande protégée ; aucun compte préexistant remplacé |

Les 7 tests Flutter ignorés comprennent des scénarios exigeant un mode ou un
lanceur particulier. Les scénarios HTTP d'authentification et de workflow sont
exécutés dans la recette PostgreSQL, sans contact avec des utilisateurs réels.

## Cas métiers et contrôles négatifs

| Cas | Résultat attendu et vérifié | Source des preuves |
|---|---|---|
| Sauvegarde/reconnexion | Profil, pathologies, traitements, rappels, mesures et documents récupérés depuis le serveur après vidage du cache de test | `test/patient_dossier_test.dart`, `test/live_workflow_test.dart` |
| Sélection de partage | Seule la mesure choisie et le document choisi sont accessibles ; une modification du dossier ultérieure ne modifie pas l'instantané partagé | `backend/tests/test_connected_workflow.py` |
| Révision périmée | 409, aucune demande créée avec une autre sélection | Test serveur et sérialisation du dossier |
| Reprise réseau | La même clé/contenu restitue la même demande ; un contenu différent avec la même clé est refusé | Tests serveur, client et HTTP réel |
| Autre patient/autre médecin/modérateur | Accès au contexte et aux pièces refusé ; le modérateur ne reçoit pas de réponse médicale privée | Tests serveur et HTTP réel |
| Brouillon | Ni le brouillon du médecin ni la proposition de traduction ne sont rendus comme réponse patient | Projections serveur, test widget, tests IA |
| Validation exacte | Texte différent ou révision dépassée refusé ; texte exact accepté | Tests serveur, widget et HTTP réel |
| Correction ou traduction | Approbation précédente masquée après sauvegarde d'une nouvelle version ; nouvelle approbation nécessaire | Tests serveur et HTTP réel |
| Révocation | Le contexte, les nouveaux téléchargements et la publication dépendant du consentement sont bloqués | Tests serveur et HTTP réel |
| FAQ | Préparation distincte, validation exacte des synonymes, recherche avec accents/diacritiques et langue choisie ; propositions non publiées invisibles | Tests serveur, widget et HTTP réel |
| Notifications internes | Un patient ne reçoit que les événements de ses demandes ; aucun texte de brouillon | Test serveur et HTTP réel |
| Panne IA | Erreur explicite et réponse directe encore enregistrable/validable | `backend/tests/test_connected_workflow.py` |
| Contrat fournisseur IA | Requête texte uniquement, `store=false`, sortie incomplète refusée, aucun appel sans configuration | `backend/tests/test_ai_assistance.py` — fournisseur simulé |
| Sauvegarde | Pas de texte privé en clair dans l'archive ; clé incorrecte/altération refusées ; fichiers privés inclus ; écrasements et pièces manquantes refusés | `backend/tests/test_backup.py` |
| Restauration de preuve | Une fixture est restaurée dans la base de test et restitue sa valeur d'origine | Test de sauvegarde ; aucune restauration sur les données de développement |
| Jeu fictif | Refus en production et sans confirmation, mots de passe aléatoires, aucune réinitialisation de comptes existants | `backend/tests/test_defense_demo.py` |

## Portée et limites de ces résultats

La recette valide un prototype logiciel, pas une application clinique certifiée.
Les captures ont été examinées sur un échantillon des parcours ; les 60 variantes
sont générées et contrôlées automatiquement. La compilation web ne prouve pas
le fonctionnement des intégrations natives Android/iOS sur appareil physique.

Le fournisseur IA réel n'a pas été appelé : le module reste désactivé sans clé
et modèle configurés. Les emails locaux ne constituent pas une livraison SMTP
réelle. Les rappels n'émettent pas d'alertes système en arrière-plan.

Les entretiens utilisateurs, l'accord du médecin référent, la revue complète
d'anonymisation, la validation clinique des traductions et le durcissement de
l'hébergement restent des actions réelles à accomplir. Le chiffrement de la
sauvegarde ne doit pas être présenté comme le chiffrement de tout PostgreSQL
et des volumes du serveur.

## Localisation des livrables

- Matrice exigence → réalisation → preuve : [CONFORMITE.md](../CONFORMITE.md).
- Architecture, données et frontières de confiance : [ARCHITECTURE.md](ARCHITECTURE.md).
- Démonstration, commandes et trame d'entretiens : [SOUTENANCE.md](SOUTENANCE.md).
- API : `backend/openapi.yaml` et `http://127.0.0.1:8000/api/docs/` en local.
- Identifiants fictifs : `backend/.local/defense-demo-accounts.json` (secret local, ignoré par Git).
- Sauvegardes et clés : `backend/.local/backups/` et `backend/.local/keys/` (secrets locaux, ignorés par Git ; à protéger et séparer pour l'exploitation).
