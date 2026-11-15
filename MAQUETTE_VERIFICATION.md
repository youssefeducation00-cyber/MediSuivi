# Vérification de la maquette — 4 novembre 2026

Référence : [maquette MediSuivi](https://www.figma.com/design/fYGHEeIDKCVWRLBK5xdTt2/Suivi-Maladies-Chroniques---Maquette-Mobile?node-id=88-2).

## Résultat

Les parcours locaux couverts par les tests fonctionnent, mais l’application n’est pas une reproduction exacte de la maquette. La validation fonctionnelle de démonstration ne vaut ni validation des services réels ni conformité graphique au pixel près.

## Vérifications réalisées

- Régénération de 108 captures Flutter : les 54 écrans du registre en français et en arabe, à 390 × 844.
- 45 tests Flutter réussis : ouverture des écrans sans exception, navigation directionnelle, dimensions effectives des SVG, localisation, mesures, consentement, rôles locaux, validation exacte des réponses, traitements, rappels et régressions.
- Analyse Flutter sans problème et compilation Web vérifiée.
- Nouvelle lecture Figma avec capture de référence pour l’accueil de choix d’espace, l’accueil patient, les tableaux de bord médecin et modérateur et les états S02, S04, S05 et S08.
- Comparaison visuelle de ces références avec les captures de l’application et revue des versions arabes des tableaux de bord.

L’ouverture des 54 écrans ne signifie pas que chaque bouton de chaque écran a été testé : les scénarios d’interaction sont ceux des tests existants. Ce contrôle est effectué dans le moteur de rendu Flutter de test ; les essais sur téléphone physique restent distincts.

## Défaut corrigé pendant la revue

Le masque arrondi des cartes s’appliquait à leur contenu **après** réduction de l’espace par les marges internes. Il coupait ainsi des lettres dans les statistiques et les extrémités de certaines barres de progression, sans provoquer d’erreur Flutter.

Le masque s’applique désormais au contour de la carte, avec les marges à l’intérieur. Le correctif conserve les dimensions et les styles existants. Les nouvelles captures des tableaux de bord FR/AR et de l’accueil confirment que les libellés et les barres sont entièrement visibles. Tous les tests ont été relancés après correction.

## Comparaison et écarts

| Élément | Constat |
| --- | --- |
| Palette, typographie, cartes et navigation | Le vocabulaire graphique de MediSuivi est repris : fond clair, bleu principal, Inter, surfaces arrondies, navigation à quatre entrées et support RTL. Cela ne certifie pas tous les espacements. |
| Accueil et choix d’espace | Les outils d’accueil/langue/déconnexion, le petit bouton assistant et le texte de démonstration ajoutent des éléments absents de Figma. Les hauteurs des cartes et leurs positions ne sont pas identiques. |
| Valeurs patient et statistiques professionnelles | Les nombres et demandes proviennent des données locales de test, au lieu des exemples statiques de Figma. Les états vides sont attendus lorsqu’aucun élément n’est enregistré. |
| Tableau de bord médecin | Les filtres et la mention du compte de démonstration sont des différences fonctionnelles conservées. Le compte n’est pas présenté comme professionnel réellement vérifié. |
| Modération | Recherche, cartes et compteurs sont présents. Les actions, catégorisation et outils FAQ supplémentaires modifient la composition des vues par rapport aux références. |
| États S04/S05 | Les boutons d’action sont dans le flux de contenu ; Figma les place près du bas de l’écran. Les bandeaux, couleurs et espacements présentent encore des écarts. |
| État S08 | L’icône de verrou et le bandeau ne reproduisent pas exactement le pictogramme bleu et la carte blanche de Figma. L’expiration de session réelle n’est pas fournie par le frontend local. |
| État S02 | Figma annonce une synchronisation automatique à la reconnexion. Le frontend indique explicitement qu’elle n’est pas encore disponible. Le comportement réel doit être implémenté avant de reprendre cette promesse. |
| Rappels et traitements | Les nouvelles pages structurées sont plus complètes que les illustrations d’origine ; les formulaires et actions supplémentaires changent la disposition. Les notifications système ne sont pas actives. |

Les quatre références S02/S04/S05/S08 auparavant inaccessibles à cause du quota Figma ont pu être lues lors de cette revue. La précédente limitation d’accès est donc levée pour ces captures ; les écarts observés ci-dessus restent à aligner si une fidélité graphique stricte est souhaitée.

Les captures actuelles se trouvent dans `build/figma-review/`. Les services non connectés — authentification frontend réelle, synchronisation Django, notifications natives et IA — restent à intégrer progressivement. Aucun de ces services n’a été activé ou simulé comme réel pendant cette vérification.
