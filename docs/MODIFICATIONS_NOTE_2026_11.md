# Modifications issues de la note du 16 novembre 2026

- Dans le circuit connecté, la liste des demandes se trie par ancienneté (par défaut), date récente ou statut. Le tri se trouve dans « Recherche et pathologie » et s’applique aux demandes chargées depuis toutes les pages API.
- Le détail d’une demande affiche au modérateur le nombre de questions du patient. « Suspendre le compte patient » exige un motif et une confirmation. Le serveur réserve cette action au modérateur, désactive le compte et conserve un événement d’audit. Les jetons existants sont refusés dès la requête suivante. L’administration peut réactiver le compte ; il n’y a ni suppression des échanges ni suspension automatique liée à un seuil.
- Le patient peut cocher « Joindre mon contexte patient » lors d’une question : âge, sexe, antécédents, allergies et traitements. La copie est figée à l’envoi. Seul le spécialiste affecté y accède avec un consentement actif ; le modérateur n’accède pas à ce contexte. Les anciennes questions ne sont pas enrichies rétroactivement.
- Les champs obligatoires de connexion, inscription, vérification, profil et question portent une étoile. Les formulaires détaillés d’antécédents possédaient déjà ce repère.
- « Aucune allergie connue » est sauvegardée dans les préférences du dossier. La case est désactivée en présence d’allergies déclarées ; l’ajout d’une allergie décoche automatiquement cette déclaration. Le contexte partagé contrôle également l’absence d’allergies dans le dossier serveur.

Les abonnements sont reportés à la demande de l’utilisateur. Les deux noms de la note ne correspondent à aucun rôle et ne sont pas ajoutés.

Aucune migration de base n’est nécessaire. Le schéma OpenAPI est actualisé. Ces changements ne déploient pas l’application.

Validation : suite Django (83 tests, 5 ignorés), tests Flutter du circuit connecté, du dossier, de l’onboarding et des antécédents ; analyse Flutter et validation OpenAPI. Les tests ajoutés couvrent les permissions de suspension, le motif, l’audit, le refus d’un jeton existant après suspension, le partage facultatif et figé du contexte, la révocation et la déclaration d’absence d’allergies.


## Complément : champs obligatoires et déclarations d’absence

L’inscription exige des champs à remplir, pas des cases de confirmation. Email, mot de passe et confirmation sont obligatoires pour le patient ; nom, email, mot de passe, spécialité et numéro professionnel pour le professionnel. Les champs portent une étoile et la progression est bloquée si un champ requis est vide. Le dossier initial exige le nom complet, la date de naissance et le sexe. Les champs facultatifs (groupe sanguin, taille, poids) restent facultatifs.

Les cases « Aucun / Aucune » sont conservées pour les maladies proposées, allergies, antécédents médicaux et familiaux, chirurgies/hospitalisations, autres maladies et traitements. Chaque rubrique doit contenir une information ou une déclaration d’absence avant de poursuivre. Ajouter une information décoche l’absence correspondante. Ces déclarations sont synchronisées et vérifiées par le serveur.


## Notice légale demandée ensuite

La référence correcte est la loi marocaine **09-08** (18 février 2009). « En connaître plus » ouvre un résumé français/arabe, avec références aux articles 1, 3, 4, 5, 7, 8, 9 et 23 à 26, et sources officielles :

- https://www.cndp.ma/wp-content/uploads/2023/11/Loi-09-08-Fr.pdf
- https://www.cndp.ma/vos-droits-en-matiere-de-protection-des-donnees-a-caractere-personnel/

Le bouton est accessible à l’inscription et sur la page Consentement. Une nouvelle case spécifique à cette notice est obligatoire pour l’inscription patient et n’est pas précochée. L’API vérifie l’accord et la version ; l’horodatage serveur est conservé. Aucun consentement médical ni IA n’est donné par cette case. La migration `accounts.0002` est appliquée localement. La notice signale les informations de l’éditeur encore manquantes et ne présente pas le prototype comme autorisé par la CNDP.

Validation : 34 tests Flutter du parcours/dossier, 5 tests du mode démonstration, 82 tests backend réussis (5 ignorés). Le schéma OpenAPI est régénéré et validé.


### Complément fourni par l’utilisateur : contact et conservation

Notice version `09-08-2026-11-17-v2` : contact **Youssef.ISSAM@emines.um6p.ma** ; conservation prévue pendant l’utilisation de l’application puis **quatre ans après la suppression du compte**. Les textes français/arabe sont actualisés. L’identité du responsable, l’hébergement et la référence CNDP restent non fournis. La durée de quatre ans correspond au choix du projet, pas à une durée imposée ou validée par la CNDP ; sa justification au regard des finalités reste nécessaire (article 3, source : https://www.cndp.ma/conditions/).

Ce complément met à jour la notice. La suppression de compte, la mesure du délai et la purge automatique ne sont pas implémentées. Les accords déjà enregistrés conservent leur version historique ; les nouvelles inscriptions exigent la version v2.


## État courant après le lot d’amélioration

La suppression de compte, la conservation à échéance et la purge sont désormais implémentées. Les mentions antérieures « pas encore implémenté » sont historiques. Le [bilan actuel](AMELIORATIONS_2026_11_17.md) décrit les fonctionnalités, leur recette et les limites d’exploitation encore présentes.
