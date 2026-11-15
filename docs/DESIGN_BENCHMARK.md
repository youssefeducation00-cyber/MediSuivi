# Benchmark et refonte MediSuivi — 12 novembre 2026

## Périmètre

Comparaison documentaire ciblée de cinq applications de santé et des principes
Material/WCAG, à partir de pages officielles publiques. Il ne s'agit pas d'un
audit des applications installées ni d'une comparaison exhaustive du marché.
Les choix esthétiques et les adaptations ci-dessous sont notre interprétation
pour MediSuivi, et non des classements d'efficacité médicale.

| Référence | Point documenté | Décision pour MediSuivi |
|---|---|---|
| [Apple Santé](https://www.apple.com/health/) | Synthèse des informations de santé et contrôle des données | Accueil centré sur les données saisies, synthèse lisible, aucun indicateur médical inventé |
| [Withings](https://www.withings.com/en-us/pages/withings-app) | Mesures, tendances et consultation des données de santé | Navigation vers les suivis, dernière mesure par maladie, contexte distinct des actions |
| [Ada](https://ada.com/app/) | Parcours guidé et confidentialité explicitée | Une intention par écran, titres clairs, explications de confidentialité séparées |
| [Medisafe](https://medisafe.com/download-the-app) | Médicaments, mesures et suivi quotidien | Action principale liée aux rappels du jour, accès aux traitements et au bilan |
| [Doctolib](https://www.doctolib.fr/sante/informations/documents/) | Documents ajoutés par photo/import et sélection avant partage | Photographie d'ordonnance avec validation, accès aux documents, aucun partage implicite |
| [Material 3](https://m3.material.io/foundations/accessible-design/overview) | Système de composants et accessibilité | Thème commun aux formulaires, cartes, dialogues et navigation |
| [WCAG : contraste](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) et [cibles](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) | Contrastes des textes et dimensions/espacement des contrôles | Contrôles tactiles principaux de 48–56 dp, contraste vérifié pour la palette principale, texte agrandi testé |

## Constats sur la version précédente

- Beaucoup de petits textes de 11 px et faible différenciation entre contenus.
- Forte répétition des boutons et des cartes bleues d'information.
- Tableau de bord construit comme une suite de blocs, avec une hiérarchie faible.
- Formulaires de suivi longs, répétition du nom de la maladie devant les champs.
- Colonne limitée à 430 px même sur grand écran.
- En-tête fixe pouvant occuper trop d'espace avec une grande taille de texte.
- Icônes de navigation peu différenciées entre les états actif et inactif.
- Présence d'un prénom d'exemple sur l'accueil lorsque le profil était vide.

## Direction retenue et réalisation

### Complément : personnalisation des maladies

Le benchmark a été approfondi à partir de deux pages d'aide officielles :
[catégories épinglées dans Apple Santé](https://support.apple.com/en-euro/guide/iphone/iphe3d379c32/ios)
et [My Focus de Withings](https://support.withings.com/hc/en-us/articles/39182232098961-Withings-App-My-Focus).
Apple permet de choisir les catégories visibles dans la synthèse ; Withings
permet d'ajouter, retirer et réorganiser des indicateurs mis en avant. Nous
retenons le principe d'un espace centré sur les choix de la personne. Les
maladies suivies de MediSuivi ne sont pas déduites de ces applications.

| Problème observé dans MediSuivi | Modification concrète | Critère de validation |
|---|---|---|
| Trois maladies affichées systématiquement | Liste commune issue des choix du compte | Un compte hypertension n'affiche ni diabète ni asthme dans ses suivis |
| Sélecteurs de mesure et de question indépendants du dossier | Même liste dans l'accueil, la saisie, l'historique, le bilan et les questions | Aucun choix hors des maladies sélectionnées |
| Ajout ultérieur obligeant à repasser par l'inscription | Page dédiée « Ajouter une maladie » | Le premier suivi, le profil et les mesures restent inchangés |
| Compte sans choix démarrant implicitement sur le diabète | État vide avec action explicite | Aucun diagnostic ajouté par défaut |
| Compteurs de dossier statiques | Noms et compteurs calculés depuis le dossier local | Les données affichées correspondent au compte courant |
| Préférences de suivi ouvrant le parcours d'inscription | Mode de personnalisation séparé | Enregistrer revient à l'accueil sans recréer le dossier |

L'accueil indique le nombre de suivis personnels, montre uniquement leurs cartes
et propose des accès directs à la mesure et à l'historique de chaque maladie.
L'ajout est explicite et ne supprime aucun suivi existant. Une sélection est
requise lors de la création du dossier. Les choix sont conservés dans le
stockage local déjà isolé par compte et environnement API, pas synchronisés
entre appareils.

Pour les dossiers plus anciens sans sélection explicite, seuls les suivis déjà
présents dans les mesures sont repris. Une sélection explicite prévaut toujours
sur ces anciens enregistrements ; aucune mesure n'est effacée.

### Identité visuelle

Bleu clinique pour les actions, marine pour la carte de synthèse, touches vertes
et roses limitées aux repères des maladies. Fond très clair, cartes blanches,
bordures discrètes, ombres réservées à la navigation. La couleur n'est pas
utilisée pour déduire un diagnostic ni la gravité d'une valeur.

Typographie Inter avec repli Noto Sans Arabic ; texte courant de 14 px,
secondaire de 12 px, titres de 24–28 px. Espacements de 8/12/16/24 px et rayons
de 14/20/24 px. Les composants partagés propagent ces règles aux parcours
patient, médecin et modérateur.

### Accueil

Nouvelle page dédiée : salutation depuis le profil, date locale formatée,
rappels réellement configurés, action principale, dernières mesures, accès aux
traitements/documents/questions/dossier et bilan. Les cartes de raccourcis
passent de deux colonnes à une selon la largeur et la taille du texte.
Les mesures sans date valide restent stockées mais ne sont pas présentées comme
les plus récentes. Aucun nom, mesure ou compteur de démonstration n'est créé.

### Navigation et formulaires

- Navigation commune avec icônes cohérentes et état sélectionné accessible.
- Onglet Suivi ouvrant le suivi des différentes maladies.
- Largeur de lecture limitée à 680 px sur grand écran.
- En-tête défilant avec le contenu pour préserver l'accès aux champs et boutons
  avec le texte agrandi et les petits écrans.
- Étape d'installation numérotée et barre de progression.
- Sections de suivi dépliables par maladie ; détails complémentaires dépliables.
- Affichage/masquage du mot de passe et focus des champs plus visible.
- Styles communs pour les dialogues, notifications et erreurs multiligne.
- Libellés techniques de stockage remplacés par une explication compréhensible.
- Traductions arabes des nouveaux textes de suivi et de confidentialité.

## Vérification

Validation du 12 novembre : suite complète avec 122 tests réussis et 6 tests
optionnels ignorés (mode démo et authentification HTTP nécessitant leur
configuration dédiée). Les parcours du dossier et de la caméra ont également
été revérifiés après les derniers ajustements de présentation. L'analyse
statique ne signale aucune erreur. La compilation web de contrôle réussit.

Les contrastes testés sont ceux des textes principaux, secondaires et discrets
sur les fonds blanc et clair, ainsi que ceux des actions bleues et de l'accent
vert : le seuil de 4,5:1 est vérifié par un test dédié.

Les captures avant/après sont produites par `test/design_review_test.dart` avec
les vraies polices. Neuf parcours sont capturés en français et en arabe : choix
d'espace, connexion, dossier général, configuration des suivis, accueil,
traitements, confidentialité, documents et ajout d'une maladie. Une capture
supplémentaire montre l'accueil avec deux maladies. Aucun profil réel n'est utilisé.

```powershell
$env:DESIGN_REVIEW='after'
flutter test --no-pub test/design_review_test.dart
```

Résultats dans `build/design-review/before/` et `build/design-review/after/`.
La version personnalisée est dans `build/design-review/personalized/`.
`test/patient_diseases_test.dart` vérifie sept scénarios de sélection, d'ajout,
de conservation des données et d'isolation entre comptes. Les anciennes suites
de parcours sélectionnent explicitement les maladies utilisées dans leurs
fixtures ; l'application ne crée pas ces diagnostics par défaut.
Les tests de boutons couvrent les largeurs 320/390/532 px et les facteurs de
texte 1/1,5/2, en français et en arabe ; ils ouvrent aussi les sections repliées.
La revue générale couvre également les écrans professionnels.

Ces vérifications de composants et de rendu ne constituent pas une
certification WCAG complète. Une étude avec des patients, une revue lecteur
d'écran et des essais sur appareils physiques restent utiles pour mesurer
l'utilisabilité réelle. La refonte ne change pas l'état des services : les
données médicales et photos restent locales ; extraction IA, synchronisation
médicale et notifications système ne sont pas activées par le design.
