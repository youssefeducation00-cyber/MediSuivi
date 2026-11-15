# Améliorations du 3 novembre 2026

Ce lot complète les parcours locaux de MediSuivi. Il conserve la présentation et les langues FR/AR existantes. Le backend Django est vérifié séparément, sans connexion globale du frontend.

## Fonctionnalités ajoutées

Les pages `/patient/treatments` et `/patient/reminders` disposent d’écrans dédiés utilisant les composants de l’application.

- Traitements : nom, posologie recopiée de l’ordonnance, statut actif/inactif, création, modification et suppression confirmée.
- Rappels : libellé, heure choisie avec le sélecteur natif Flutter, récurrence quotidienne, du lundi au vendredi ou une fois, activation et association facultative à un traitement actif.
- Suivi : action « effectué » ou « ignoré », historique horodaté, refus d’un second enregistrement le même jour. Une édition conserve l’historique et l’enregistrement du jour. Un rappel ponctuel est désactivé après enregistrement.
- Accueil : affiche les rappels configurés à suivre aujourd’hui, triés par heure, avec accès à leur gestion. Les rappels désactivés, terminés aujourd’hui ou réservés aux jours ouvrés pendant le week-end n’y figurent pas.
- Une suppression de traitement est refusée tant qu’un rappel lui est associé. L’utilisateur peut modifier le rappel pour retirer l’association, puis supprimer le traitement.

La récurrence « une fois » correspond à un rappel local à effectuer une seule fois ; aucune date future personnalisée ni notification système n’est programmée. « Effectué » est une déclaration de l’utilisateur, sans vérification de prise ni recommandation médicale. Désactiver un traitement ne modifie pas automatiquement les rappels existants : ils restent configurables séparément.

## Corrections

- Le contenu d’une ancienne sauvegarde est validé avant d’être copié dans le stockage sécurisé ou retiré des préférences. Une sauvegarde illisible est conservée.
- Le suivi ne plante plus lorsqu’une ancienne mesure contient une date illisible. Ces lignes restent dans le stockage et un message signale leur exclusion des courbes.
- La dernière mesure est déterminée sur l’historique disponible, indépendamment du filtre de 7/30/90 jours des courbes.
- Les graphiques ignorent les valeurs non numériques ou non finies et ne mélangent pas les unités.
- Les modifications des collections passent par la file d’écriture sérialisée : deux créations simultanées ne s’écrasent pas mutuellement.

## Données locales

`lib/core/care_plan.dart` contient les validations et les opérations métier ; `lib/features/shared/care_plan_screen.dart` contient les formulaires et l’affichage. Les anciens libellés libres sont conservés et reçoivent un identifiant stable lors de l’ouverture de ces pages. Aucun horaire ni aucune posologie ne sont inventés pour les anciens éléments : l’utilisateur les renseigne en les modifiant.

| Collection | Champs structurés |
| --- | --- |
| `treatments` | `id`, `name`, `dosage`, `active`, `text`, `date` |
| `reminders` | `id`, `title`, `time` (`HH:mm`), `recurrence`, `treatmentId`, `enabled`, `completedDate`, `history`, `text`, `date` |

Le stockage sécurisé existant est réutilisé. La suppression d’un rappel retire également son historique local. Les formulaires d’inscription antérieurs restent compatibles ; leurs libellés libres peuvent être complétés dans les nouvelles pages.

## Vérification

- `flutter analyze` : analyse sans problème.
- `flutter test` : 41 tests, dont 10 tests pour la migration invalide, la conservation des anciens éléments, les associations, les doubles enregistrements, la récurrence, les écritures simultanées, les formulaires FR/AR et les régressions du suivi.
- Backend : 44 tests réussis sur un PostgreSQL temporaire isolé avec migrations appliquées ; arrêt du serveur de test après exécution.
- Compilation Web vérifiée avec les ressources locales.

## Suite restant à intégrer

Notifications Android/iOS avec permissions et programmation native ; authentification réelle du frontend et synchronisation progressive avec Django ; documents durables et partage autorisé ; fournisseur IA côté serveur pour les seuls brouillons médecin. Ces services ne sont pas simulés comme actifs dans les nouveaux écrans.
