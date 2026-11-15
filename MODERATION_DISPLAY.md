# Affichage de la modération — 4 novembre 2026

À partir de la capture fournie, contrôle ciblé de `/moderator/queue` à 532 × 922 et 360 × 800, en français/arabe et avec un agrandissement du texte de 100 %, 150 % et 200 %.

## Défauts reproduits et corrigés

- Les onglets de navigation conservaient une hauteur fixe quand le texte était agrandi. Le test reproduisait un débordement vertical. Leur hauteur s’adapte maintenant à deux lignes de libellé et à la taille du texte.
- L’en-tête pouvait déborder horizontalement en arabe sur un écran étroit avec un texte agrandi. Le bouton de langue occupe désormais l’espace disponible sans pousser les boutons hors de l’écran.
- Les trois statistiques restent côte à côte à taille normale. Lorsque leur texte devient trop grand, les cartes se répartissent sur plusieurs lignes pour conserver des libellés lisibles.
- Le fond du contenu, de la navigation, des zones de sécurité et de la page HTML est explicitement harmonisé avec celui de MediSuivi.

Le précédent correctif du masque arrondi des cartes reste en place. Les tests vérifient que les coins des rectangles des libellés de statistiques se trouvent à l’intérieur du masque, afin d’éviter les lettres coupées comme sur la capture.

## Vérification et limite

`test/moderator_layout_test.dart` couvre les 12 configurations de taille/langue/texte, les limites de navigation, une zone de sécurité inférieure et la visibilité des libellés. La suite complète passe 46 tests Flutter. Analyse et compilation Web vérifiées.

Captures de contrôle : `build/moderator-layout/`. Les captures régénérées ne montrent pas la bande sombre de la capture utilisateur. La fenêtre MediSuivi n’était pas accessible à l’outil de contrôle Windows ; la cause exacte de cette bande dans le navigateur de l’utilisateur n’est donc pas certifiée. Les fonds explicites évitent qu’une zone non peinte de l’application apparaisse sombre.

Pour voir cette version, redémarrer l’exécution Flutter. Une compilation Web seule ne remplace pas le code déjà chargé dans une fenêtre de développement ouverte. Les données de demandes n’ont pas été modifiées et aucun exemple n’a été ajouté.
