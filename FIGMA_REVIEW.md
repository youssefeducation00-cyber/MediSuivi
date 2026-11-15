# Revue de la maquette MediSuivi

Contre-vérification du 4 novembre 2026 : voir [MAQUETTE_VERIFICATION.md](MAQUETTE_VERIFICATION.md).
Les quatre références précédemment bloquées ont été récupérées. Un défaut de
découpage du contenu des cartes a été corrigé. La suite actuelle passe 45 tests ;
des écarts de disposition et des intégrations fonctionnelles restent documentés.

Source : [Maquette Figma, page 88:2](https://www.figma.com/design/fYGHEeIDKCVWRLBK5xdTt2/Suivi-Maladies-Chroniques---Maquette-Mobile?node-id=88-2).

## Périmètre et changements

La page contient 54 écrans : 16 écrans d’inscription/authentification, 17 écrans patient, 6 écrans de modération, 7 écrans médecin et 8 états particuliers, avec l’accueil patient français et arabe compté dans les écrans patient. L’inventaire des nœuds et des textes récupérés se trouve dans [tools/figma_inventory.json](tools/figma_inventory.json).

- Composants partagés : fond `#F7F9FC`, surfaces blanches, bordures `#E6ECF3`, cartes arrondies, espacements, boutons et typographie Inter avec Noto Sans Arabic en secours. Les polices et leurs licences OFL sont livrées localement.
- Les icônes vectorielles de navigation et de retour sont issues de Figma. Les 201 emplacements d’assets récupérés correspondent à 22 fichiers SVG distincts. Aucun téléchargement Figma n’est nécessaire au fonctionnement de l’application.
- En-têtes plus compacts, retour et accueil au début de la ligne : à gauche en français et à droite en arabe. Le bouton de langue reste accessible.
- Navigation patient à quatre onglets, comme la maquette ; l’assistant reste accessible par son petit bouton à icône sur l’accueil. Son ancienne carte textuelle en doublon est retirée.
- Inscription : progression segmentée, cartes des maladies, consentements et antécédents, cartes de langue, état de réussite avant le titre. Les anciens pourcentages d’étapes en doublon ne sont plus affichés ; les index des champs sauvegardés sont conservés.
- Suivi patient : `/patient/diabetes`, `/patient/hypertension` et `/patient/asthma` affichent le résumé et les courbes ; `/patient/add-measure` affiche la saisie ; `/patient/history` affiche l’historique. La pathologie est transmise entre ces vues. `/patient/tracking` conserve sa vue complète.
- Médecin : cartes des demandes, statistiques locales, éditeur, validation exacte de la réponse et validation distincte de la FAQ. Les filtres restent disponibles dans une section repliable.
- Modération : recherche dans la file, compteurs locaux, sélection de la demande transmise entre les écrans, actions propres aux écrans de précision/rejet/affectation, spécialistes présentés en cartes et journal dédié. La catégorisation et la préparation de FAQ restent accessibles dans des sections repliables.
- FAQ et questions : même colonne de contenu, cartes, filtres et barre de navigation que le reste de l’application.

## Différences fonctionnelles conservées

Les valeurs, comptes professionnels et dossiers illustratifs de Figma ne constituent pas des données réelles. Les demandes, mesures et réponses de ces vues proviennent de la démonstration locale, avec des états vides lorsque nécessaire. L’IA médicale, les passkeys, les notifications système et le backend ne sont pas connectés par cette modification. La vérification professionnelle n’est pas présentée comme réelle dans l’espace médecin de démonstration.

Les boutons d’accueil, de langue et de déconnexion déjà demandés sont conservés, même lorsqu’ils ne figurent pas dans la maquette. Les formulaires gardent les contrôles nécessaires à leurs fonctionnalités actuelles, notamment les unités, la langue de la réponse, les consentements et les validations. Le contenu médical saisi n’est pas traduit automatiquement. La barre d’état du téléphone est gérée par le système et n’est pas reproduite avec une heure fictive.

Il s’agit d’une harmonisation des écrans fonctionnels avec la maquette, pas d’une preuve de correspondance pixel par pixel : les données dynamiques, les textes de démonstration et les contrôles supplémentaires changent naturellement certaines hauteurs et positions.

## Limite de lecture Figma

50 écrans ont fourni leur contexte détaillé et leur capture de référence. Le quota du connecteur Figma Education a empêché la récupération détaillée de S02 (hors ligne), S04 (précision demandée), S05 (demande rejetée) et S08 (session expirée). Leurs écrans existants sont conservés et bénéficient des composants communs ; leur conformité visuelle individuelle à Figma n’est pas certifiée.

## Vérification

- `flutter analyze` : aucune erreur ni avertissement.
- `flutter test` : 31 tests, dont ouverture des 54 parcours de la maquette en français et arabe sur une surface 390 × 844, vérification des positions de navigation et des dimensions effectives des SVG.
- Les tests existants de saisie, persistance, consentement, contrôle des rôles, rédaction et validation médicale sont conservés. Les tests de saisie hypertension/asthme passent par le bouton d’ajout de leur nouveau résumé.
- `flutter build web` : compilation réussie avec les assets locaux.
- Captures de revue générées dans `build/figma-review/` et examinées avec les données de test. Ce dossier n’est pas livré comme source du frontend.

Pour régénérer les captures sous PowerShell, depuis la racine du projet :

```powershell
$env:FIGMA_REVIEW = '1'
flutter test test/figma_review_test.dart
Remove-Item Env:FIGMA_REVIEW
& ([scriptblock]::Create((Get-Content -Raw -Encoding UTF8 tools/review_figma.ps1)))
```

Après ajout des polices et du package SVG, arrêter puis relancer `flutter run` pour actualiser toutes les ressources de l’application.
