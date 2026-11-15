# MediSuivi — benchmark et refonte visuelle

Date de consultation : 13 novembre 2026.

Complément ultérieur du même jour : le circuit professionnel connecté décrit
comme restant à réaliser dans ce benchmark a ensuite été intégré. Se reporter à
[la conformité actuelle](../CONFORMITE.md) pour son état et ses tests.

## Objectif et méthode

Rendre le suivi de santé plus clair, agréable et rassurant, tout en conservant
les données, les parcours et la version arabe. Le périmètre porte sur l'identité,
l'accueil, les formulaires, les suivis, les listes et la navigation.

Ce benchmark compare sept produits complémentaires à partir de leurs pages
officielles et de leur documentation publique. Les applications concurrentes
n'ont pas été installées ni évaluées avec des comptes payants. Les observations
ne constituent donc ni un classement clinique, ni une mesure de satisfaction
des utilisateurs. Les choix visuels ci-dessous sont nos adaptations à MediSuivi.

L'évaluation croise huit critères : hiérarchie de l'information, action du jour,
lisibilité des mesures, accès au dossier, états vides, personnalisation,
accessibilité et adaptation aux langues/tailles d'écran. Les sources servent à
identifier des principes ; les captures locales servent à vérifier leur mise
en œuvre dans notre application.

## Comparaison des références

| Référence et source officielle | Ce que documente la source | Principe retenu | Adaptation à MediSuivi |
|---|---|---|---|
| [Apple Santé](https://www.apple.com/health/) et [introduction à Santé](https://support.apple.com/en-ie/guide/iphone/iphbb8259c61/ios) | Regroupement des données, détails, tendances et points marquants | Distinguer synthèse et exploration | Une vue d'ensemble compacte, puis une carte par pathologie et un accès à l'historique |
| [Withings App](https://www.withings.com/en-us/pages/withings-app) et [My Focus](https://support.withings.com/hc/en-us/articles/35730370554257-Withings-App-My-Focus) | Indicateurs personnalisables et accès rapide aux mesures épinglées | Montrer les suivis pertinents pour la personne | Conserver uniquement les pathologies choisies, avec une action explicite pour en ajouter |
| [Oura — utilisation de l'application](https://support.ouraring.com/hc/en-us/articles/360058599753-How-to-Use-the-Oura-App) | Séparation entre Today, Vitals et My Health ; informations quotidiennes et historique | Donner une priorité au quotidien | Une carte du jour proposant la mesure, les rappels ou la personnalisation selon les données disponibles |
| [Medisafe](https://medisafe.com/download-the-app) | Gestion des médicaments et des mesures, rapports de suivi | Relier l'action quotidienne au bilan | Rappels du jour visibles et accès au bilan, sans ajouter de conseil de dosage |
| [Doctolib — documents](https://www.doctolib.fr/sante/informations/documents/) | Espace documentaire, import/photo et sélection avant partage | Identifier clairement le dossier personnel | Documents accessibles depuis l'accueil ; les possibilités de partage restent celles effectivement implémentées |
| [Ada](https://ada.com/app/) | Parcours d'évaluation guidé et contrôle des données | Un parcours accompagné, avec des intentions claires | Titres explicites, formulaires progressifs et informations de confidentialité lisibles ; aucune évaluation de symptômes ajoutée |
| [NHS App — hubs](https://design-system.nhsapp.service.nhs.uk/patterns/hub-page/) | Navigation persistante et accès aux services par catégories compréhensibles | Donner des repères stables | Navigation à quatre entrées conservée ; catégories traitements/documents/questions/dossier regroupées en accès directs |

## Références de conception et d'accessibilité

- [WCAG 2.2 — contraste minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) : 4,5:1 pour les textes courants, avec les exceptions décrites par la norme. Les tests du projet vérifient les principales paires de couleurs, pas une certification complète de tous les écrans.
- [WCAG 2.2 — taille des cibles](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum) : minimum de 24 × 24 pixels CSS ou conditions d'espacement/exceptions. MediSuivi conserve des contrôles principaux plus grands, généralement de 48 à 56 pixels logiques Flutter ; ces unités ne constituent pas une équivalence normative automatique.
- [Material — typographie](https://m3.material.io/styles/typography/applying-type) : source officielle identifiée, mais son contenu exige JavaScript dans le lecteur utilisé. Les décisions typographiques ne sont pas présentées comme un audit complet de cette page.
- [Material 3 — système de couleurs](https://developer.android.com/develop/ui/compose/designsystems/material3) : rôles cohérents pour les surfaces et leurs contenus. Adaptation manuelle de la palette existante, sans ajouter de bibliothèque.

## Diagnostic visuel de MediSuivi avant intervention

Captures de référence : `build/design-review/before-polish/`.

1. Le tableau de bord empilait ses contenus dans une même colonne, même sur un grand écran.
2. Une grande carte foncée dominait la page ; les catégories en dessous manquaient de différenciation.
3. Le dernier résultat d'une pathologie était présenté dans une ligne de liste, avec peu d'espace pour sa date et son unité.
4. La navigation active était assez proche de l'état inactif.
5. Les listes vides se limitaient souvent à une phrase, sans expliquer la prochaine action.
6. Les graphiques utilisaient des textes de 8 et 10 pixels et tentaient de faire tenir jusqu'à 14 colonnes dans la largeur du téléphone.
7. L'accueil de connexion répétait deux commandes de langue.
8. Certains textes indiquaient encore un stockage uniquement local après l'intégration de la sauvegarde serveur.
9. Les cartes des demandes professionnelles avaient une police et des espacements plus petits que le reste du produit.

## Direction retenue

Une esthétique calme, structurée et chaleureuse : bleu profond aux nuances
pétrole, menthe pour les zones d'accompagnement, surfaces blanches et fond très
légèrement teinté. Le bleu reste la couleur des liens et des actions courantes.
La lavande et le rose pâle distinguent les catégories documentaires sans
représenter un niveau de risque médical.

Le logo existant est conservé. Un motif vectoriel d'orbites et de pulsation
prolonge son identité dans l'accueil. Ce motif est décoratif et ne représente
aucune mesure, aucun score et aucune donnée médicale.

| Élément | Décision appliquée |
|---|---|
| Fond | `#F3F7F8`, calme et légèrement teinté |
| Texte principal | `#193B49`, contraste soutenu |
| Couleur de marque sombre | `#153A49`, navigation active et surfaces principales |
| Bleu d'action | `#215CB5` |
| Accent et menthe | `#11695D` / `#BFEADC` |
| Typographie | Inter et Noto Sans Arabic déjà embarquées ; titres mieux hiérarchisés et textes secondaires moins petits |
| Cartes | Rayons cohérents autour de 20–28, bordures légères et ombres discrètes |
| Navigation | État actif sombre, icône et texte blancs, libellés conservés |
| Mise en page | Accueil jusqu'à 1120 pixels logiques ; deux colonnes quand l'espace et la taille du texte le permettent |
| Formulaires | Colonne limitée à 560 sur les parcours sans navigation ; champs et boutons cohérents |
| Courbes/mesures | Graphiques en colonnes lisibles et défilables horizontalement, valeurs et dates plus grandes, unités préservées |

## Réalisation par parcours

### Entrée et authentification

Logo mis en scène avec un motif léger, message de marque, choix patient et
professionnel conservés. Le changement de langue reste en haut, sans deuxième
sélecteur redondant. Les écrans conservent leurs formulaires et messages
d'erreur existants. Le design ne prétend pas ajouter une nouvelle protection
cryptographique.

### Accueil patient

La carte du jour propose une action selon le contexte existant : choisir un
suivi, enregistrer une mesure ou consulter les rappels. Les compteurs sont
calculés à partir des données du compte. Chaque carte de pathologie affiche le
dernier résultat disponible, sa date, et les actions Mesurer/Historique.

Sur ordinateur, les suivis et l'espace documentaire se placent côte à côte.
Sur téléphone ou avec du texte fortement agrandi, la page repasse en colonne.
L'espace santé devient une liste claire avec des icônes différenciées et un
accès au bilan. Les données absentes sont explicitement signalées.

### Suivis, traitements et documents

Les graphiques conservent leur sélection de 14 valeurs et leur filtrage par
unité, mais donnent davantage de place aux libellés. Les listes vides
traitements/rappels/documents ajoutent une icône et une explication. La liste
et les formulaires existants restent accessibles. Le bilan copiable est
présenté sur une surface dédiée, avec un interligne plus confortable.

### Espaces professionnels

Les composants partagés, en-têtes, cartes et navigation adoptent la nouvelle
palette. Les cartes de demandes ont davantage de respiration et un texte
principal plus grand. Le circuit professionnel conserve ses limites de
démonstration documentées : cette refonte n'implémente pas sa transmission réelle.

## Validation et limites

Les captures de la galerie utilisent des données fictives dans un stockage
de test isolé. Aucune information personnelle n'est ajoutée au compte réel.
La galerie couvre dix routes dans les deux langues, avec trois configurations :
390 × 844, 1440 × 1000 et 320 × 860 avec texte à 200 %.

Les contrôles comprennent l'analyse Flutter, les tests de contraste, les
parcours, les données persistantes, les captures et la compilation web. Les tests automatiques
et les captures ne remplacent pas une séance d'usage avec des patients, ni
un audit d'accessibilité complet avec lecteur d'écran.

Résultats : analyse sans problème ; 133 tests Flutter réussis et 6 tests
optionnels ignorés. Après le dernier ajustement de densité mobile, 21 contrôles
ciblés supplémentaires passent, dont la galerie des 60 configurations et les
captures des graphiques. La compilation web debug est également vérifiée.

Aperçus issus de l'application :
[planche mobile FR/AR](previews/medisuivi-redesign.png) et
[accueil ordinateur](previews/medisuivi-desktop.png).

## Prochaines validations produit recommandées

1. Faire réaliser cinq tâches par des personnes francophones et arabophones : retrouver une mesure, en ajouter une, retrouver un document, modifier un rappel et retrouver son profil.
2. Mesurer les erreurs, les retours en arrière et la compréhension des états vides plutôt que demander seulement si l'interface est jolie.
3. Vérifier les parcours avec lecteur d'écran et sur un appareil Android réel avant publication.
4. Connecter le circuit professionnel réel ; les progrès visuels ne doivent pas masquer les fonctions encore simulées.

Cette version vise une amélioration concrète et vérifiable de MediSuivi ; elle
ne revendique pas un classement de « meilleure application » sans étude comparative.
