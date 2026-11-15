# Audit et corrections — 12 octobre 2026

Périmètre : backend existant, permissions, workflow, validations, documentation et
tests Flutter. Aucun remplacement du design ni connexion globale au backend.

## Défauts corrigés

| Problème | Correction |
|---|---|
| Ancien spécialiste pouvant consulter une proposition FAQ après modification du contexte d'attribution | Filtrage par spécialiste courant, consentement actif et révision actuelle de la source |
| Révision périmée restant accessible dans les propositions FAQ du spécialiste | Source de proposition obligatoirement alignée sur la révision courante |
| Deux refresh JWT simultanés pouvant être renouvelés | Transaction et verrouillage du jeton, puis nouveau contrôle de blacklist après verrouillage |
| Code MFA encore utilisable après réinitialisation du mot de passe | Invalidation de tous les challenges non consommés du compte |
| Vérification email susceptible de réactiver un compte déjà vérifié puis désactivé | La vérification ne change plus l'activation d'un compte déjà vérifié |
| Consommation et émission de codes avec ordre de verrouillage différent | Ordre uniforme utilisateur puis challenge ; état du compte relu sous verrou |
| Erreur SMTP brute lors d'une inscription ou demande de code | HTTP 503 sans détails internes ; rollback du compte et du challenge en cas d'échec |
| Inscriptions simultanées sur la même adresse pouvant produire une erreur serveur | Conflit d'unicité converti en erreur de validation contrôlée |
| Associations patient–maladie simultanées ou modifiées pouvant violer l'unicité | Conflits capturés dans des transactions et retournés en validation HTTP 400 |
| Changement partiel de maladie ignorant une prescription de débit déjà déclarée | Validation des valeurs effectives après fusion des champs existants et nouveaux |
| Fuseau horaire invalide pouvant produire ValueError | Retour d'une erreur de saisie HTTP 400 |
| Antécédent daté dans le futur accepté | Validation de la date côté serializer |
| Identifiant invalide ou objet devenu inaccessible entre deux lectures pouvant produire une erreur serveur | Lecture filtrée et verrouillée avec gestion REST du 404 |
| Fichier privé manquant entraînant une erreur serveur | Retour 404 sans chemin interne |
| Document supprimé entre validation de question et création des pièces jointes | Relecture et verrouillage des documents avant association |
| Document non partagé supprimé en base mais fichier restant sur disque | Suppression du fichier après commit ; conservation des documents liés à une demande |
| OpenAPI imposant les champs access/refresh dans une réponse de challenge MFA | Champs conditionnels optionnels, schéma régénéré |

## Vérification

44 tests sur PostgreSQL : succès. Les migrations s'appliquent sur une base vide.
Les tests concurrents vérifient la validation de révision et la rotation du refresh.
Les tests ajoutés reproduisent les entrées invalides, la panne SMTP, les codes
invalidés, le filtrage des propositions, les fichiers manquants et la suppression
des fichiers non partagés. OpenAPI validé sans avertissement.

Flutter : analyse sans problème détecté et 26 tests réussis. Aucun changement
de code Flutter n'a été nécessaire lors de cet audit.

## Ce qui reste à intégrer

La configuration `.env`, une base de développement permanente et SMTP réel
nécessitent les paramètres de l'environnement choisi. Le frontend conserve ses
comptes et données de démonstration tant que sa connexion progressive n'est pas
réalisée. Push/notifications, passkeys/SMS, justificatifs professionnels uploadés,
IA facultative, extraction documentaire et synchronisation hors ligne restent
des fonctionnalités à développer, déjà distinguées dans le README. Elles ne sont
pas présentées comme corrigées ou opérationnelles par cet audit.

Ces contrôles ne constituent pas une recette de production ou une validation
clinique. Les permissions et limites vérifiées sont celles des tests décrits,
pas une garantie d'absence de tout défaut futur.
