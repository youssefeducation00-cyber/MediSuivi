# Corrections du 4 novembre 2026

L’analyse initiale et les 41 tests existants passaient. Quatre cas supplémentaires ont été reproduits par des tests qui échouaient avant correction et passent après correction.

| Erreur reproduite | Correction |
| --- | --- |
| L’accueil pouvait planter en triant une ancienne mesure sans date. | Validation des dates avant le tri et tri chronologique ; aucune suppression des données enregistrées. |
| Une mesure structurée contenant une entrée illisible pouvait faire planter son affichage. | Validation des valeurs et des unités avant affichage ; libellé « Mesure incomplète » si aucun indicateur exploitable. Réutilisation du même formateur sur l’accueil et dans le suivi. |
| Une date ISO compacte valide (`AAAAMMJJ`) pouvait provoquer une erreur de découpage dans les courbes. | Construction du libellé jour/mois depuis la date analysée, sans découpage de la chaîne brute. |
| Modifier l’heure d’un rappel ouvrait le sélecteur sur l’heure actuelle. | Le sélecteur reprend l’heure enregistrée ; l’heure actuelle sert seulement de valeur de repli pour un rappel non configuré. |

Le graphique hérité ignore également les valeurs non numériques, non finies ou négatives et protège le calcul de hauteur lorsque toutes les valeurs sont nulles.

Tests de régression : `test/error_regressions_test.dart`.

Vérifications de cette version :

- `flutter analyze` : aucun problème signalé.
- `flutter test` : 45 tests réussis, dont les parcours français/arabe et les quatre nouvelles régressions.
- `backend/.venv/Scripts/python.exe backend/tools/test_postgres.py` : 44 tests réussis sur PostgreSQL isolé, migrations appliquées et serveur de test arrêté.
- `flutter build web --no-wasm-dry-run` : compilation vérifiée.

Cette vérification ne remplace pas les essais natifs sur téléphone ni la recette des services qui restent non connectés.
