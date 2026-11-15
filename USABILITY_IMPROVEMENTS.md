# Améliorations d’utilisation — 4 novembre 2026

## Mesures

- Choix de la date avec le calendrier Flutter et de l’heure avec le sélecteur horaire.
- Affichage localisé et lisible, sans demander de saisir une date technique ISO.
- L’annulation d’un sélecteur conserve la date précédente et la mesure en cours de saisie. Une heure future est refusée.
- Le stockage conserve le format de date existant ; aucune mesure déjà enregistrée n’est modifiée.

## Historique

- Choix de la pathologie directement dans l’historique.
- Filtre supplémentaire pour la glycémie : tous les contextes, à jeun, avant repas ou après repas.
- Le filtre s’applique à la liste et aux courbes, en complément de la période 7/30/90 jours. Il n’efface aucune donnée.
- Le résumé « dernière mesure » reste indépendant de ces filtres.

## Rappels et traitements

- Recherche dans le nom, la posologie recopiée et l’heure lorsqu’ils existent.
- Filtres tous/actifs/inactifs, avec bouton pour effacer la recherche.
- Message distinct lorsque les éléments existent mais qu’aucun ne correspond aux filtres.
- Les filtres restent propres à la page ouverte et ne modifient pas les statuts enregistrés.

## Recherche FR/AR

`lib/core/search_text.dart` fournit une normalisation réservée à la recherche : casse, espaces répétés, accents latins composés/décomposés, ligatures, voyelles et allongements arabes, variantes courantes de l’alef et du ya.

Cette recherche est utilisée dans la FAQ, la modération et les listes de rappels/traitements. Les listes recherchent tous les mots saisis ; la FAQ conserve son classement par nombre de mots correspondants. Les textes originaux, les posologies et les réponses médicales ne sont ni réécrits ni traduits. Les filtres de validation et de langue de la FAQ restent obligatoires.

## Vérification

Six nouveaux tests dans `test/usability_test.dart` couvrent les sélecteurs, l’annulation, l’enregistrement, les filtres réversibles, la recherche et l’invisibilité des brouillons FAQ.

La matrice d’affichage des boutons couvre aussi les nouveaux sélecteurs de date/heure dans les deux langues, sur trois largeurs et avec un texte à 100/150/200 %.

La suite complète passe 72 tests Flutter. Analyse Flutter et compilation Web vérifiées.

Ces fonctions utilisent le stockage local existant. Cette modification ne connecte pas le frontend à Django et n’active aucun fournisseur IA ni notification système.
