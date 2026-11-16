# Audit modérateur et médecin

16 novembre 2026. Revue du routage Flutter, des écrans démo et connectés, du workflow local, des autorisations Django, de la validation médicale et de la FAQ. Les tests utilisent des données synthétiques et une base PostgreSQL temporaire isolée.

## Corrections réalisées

| Problème | Correction |
| --- | --- |
| Profil modérateur affichant la file | Identité du compte, historique de ses propres actions et onglet actif correct |
| Liste Demandes démo ouvrant le détail dans la liste | Navigation vers la fiche et initialisation de sa catégorie |
| Dossier médecin connecté ouvrant une fiche générique | Ouverture du contexte et sélection de l’onglet Dossier |
| Actions démo autorisées après rejet ou révocation du consentement | Contrôles dans le workflow et masquage des commandes |
| Recatégorisation conservant médecin et brouillon | Désaffectation, invalidation du brouillon, nouvelle version et contrôle des mesures jointes |
| Rejet ou précision conservant une ancienne affectation | Retrait du médecin et invalidation de la version précédente |
| Double validation locale d’une réponse publiée | Validation uniquement dans l’état « en validation » |
| Demandes clôturées inaccessibles au médecin démo | Consultation avec réponse validée, sans modification |
| Profils dépendant du catalogue des maladies | Suppression de cette dépendance |
| Modifications concurrentes écrasant une version récente | Contrôle atomique de la version attendue pour modération et brouillons |
| Retrait de vérification professionnelle sans retrait des lectures | Liste et détail inaccessibles au spécialiste non vérifié |
| Traduction ou téléchargement effaçant le texte en cours | Conservation de la saisie lors des rechargements ; remise à zéro explicite après sauvegarde |
| Erreur de sauvegarde masquant l’éditeur | Conservation du texte, affichage de l’erreur et possibilité de réessayer |
| Refus d’accès pendant une action laissant le contexte visible | Effacement du contexte sur erreurs 401, 403 et 404 |
| Attestation FAQ réutilisable après actualisation | Nouvelle vérification du texte exact après rechargement |
| Traduction conservée après changement de version | Invalidation de la proposition devenue périmée |

## Fonctionnalités ajoutées

- Recherche par identifiant, texte et pathologie, avec normalisation des accents.
- Filtre de pathologie et compteur de résultats en mode connecté.
- Filtres des demandes rejetées et clôturées ; maintien du filtre choisi quand ses résultats disparaissent.
- Recherche médecin démo et filtre des demandes clôturées.
- Messages distincts pour liste vide et recherche sans résultat.
- Rechargement d’un brouillon enregistré avec confirmation avant abandon de la saisie.
- Détection d’une version serveur modifiée pendant la rédaction, sans suppression du texte saisi.
- Identité et spécialité du profil connecté ; identité visible même en cas d’échec du chargement de l’activité.
- Messages de réussite après action et rechargement réussis.
- Contrôle des champs obligatoires avant transmission d’une préparation FAQ.
- Mise à jour du schéma OpenAPI.

## Vérifications

- Suite Flutter complète : 145 tests réussis, 7 ignorés.
- PostgreSQL : 80 tests exécutés, 78 réussis et 2 ignorés.
- Régressions ciblées : Profil → Demandes → Détail, reprise après erreur, traduction préservant la saisie, révocation, rejet, recatégorisation, clôture et validation unique.
- Analyse statique Flutter sans problème signalé ; schéma OpenAPI généré et validé.

## Livraison et limites

Livrer Flutter et le backend ensemble pour bénéficier de l’historique personnel et des protections de concurrence. Aucune migration de base n’est nécessaire. `expected_revision` reste optionnel pour les anciens clients ; le Flutter modifié le transmet pour la modération et les brouillons.

Les tests HTTP de bout en bout et captures conditionnés par la configuration restent ignorés dans la suite standard. Aucun essai avec comptes réels, téléphone physique ou fournisseur IA réel n’a été effectué. Les tests d’affichage couvrent les tailles et langues de la suite existante.

La saisie est conservée pendant les actualisations et erreurs récupérables, mais n’est pas sauvegardée automatiquement après fermeture de l’application ou changement d’écran. L’IA dépend de sa configuration et du consentement ; la rédaction directe reste disponible. Cet audit ne garantit pas l’absence de tout bug.
