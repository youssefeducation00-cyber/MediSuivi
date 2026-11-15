# Affichage des boutons — 4 novembre 2026

## Périmètre vérifié

Les 54 pages du registre et 6 routes complémentaires ont été ouvertes avec les polices de l’application :

- Largeurs de 320, 390 et 532 pixels, hauteur de 844 pixels.
- Français et arabe, direction native LTR/RTL.
- Texte à 100 %, 150 % et 200 %.

Cela représente 1 080 ouvertures de page. Pour chaque configuration, les tests contrôlent les erreurs de rendu, l’absence de troncature des libellés des boutons standards et la présence d’un libellé accessible sur les boutons à icône. Les sections repliables sont ouvertes et les menus des sélecteurs sont affichés puis refermés.

Des contrôles supplémentaires sur petit écran avec texte à 200 % couvrent les formulaires d’édition des rappels et traitements, les actions des dialogues, les sélecteurs de récurrence/traitement, le sélecteur horaire et le bouton de récupération de l’erreur de démarrage.

Les essais utilisent exclusivement des données fictives et un stockage simulé.

## Corrections apportées

1. Dans le résumé du suivi, le libellé « Dernière mesure » et le bouton « + » pouvaient déborder à 320 pixels avec un texte à 200 %. Leur disposition passe maintenant sur plusieurs lignes lorsque nécessaire.
2. Certains sélecteurs de pathologie ou de langue pouvaient dépasser leur largeur, notamment en arabe. Ils utilisent la largeur disponible ; les lignes des menus peuvent adapter leur hauteur aux textes longs. Le même comportement s’applique aux sélecteurs du formulaire de rappel.
3. Sur l’écran d’erreur de démarrage, le texte français agrandi pouvait déborder de 160 pixels et rendre le bouton « Réessayer » difficile à atteindre. Le contenu est désormais défilable et respecte les zones de sécurité.
4. Les coches des choix sélectionnés sont explicitement blanches pour rester visibles sur le bleu de sélection.

La palette, les actions des boutons et les règles de rôle/consentement sont conservées.

## Résultats et limites

- `flutter analyze` : aucun problème.
- `flutter test` : 66 tests réussis, dont les 20 nouveaux contrôles de `test/button_display_test.dart`.
- Compilation Web vérifiée.

Ce contrôle porte sur le rendu et l’accessibilité des libellés dans les situations testées. Il ne prétend pas parcourir toutes les combinaisons possibles de données, tous les états de chargement ou tous les appareils physiques, et n’active pas les services encore non connectés.
