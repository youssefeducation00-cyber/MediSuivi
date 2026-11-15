# Analyse du frontend MediSuivi

Analyse du 9 octobre 2026. Aucune modification Flutter ni connexion API.

## Sources inspectées

`lib/app.dart`, `core/app_store.dart`, `core/medical_workflow.dart`,
`core/measurement_format.dart`, spécifications des écrans patient, médecin,
modérateur, onboarding et états, renderers de suivi, assistant de questions,
workflow, FAQ et formulaires ; `pubspec.yaml`, `IMPLEMENTATION.md`, `CONFORMITE.md`.

## Parcours et besoins serveur

| Frontend | État actuel | Backend |
|---|---|---|
| Choix du rôle, connexion, inscription, vérification | Identités fictives et code modérateur affiché localement | Comptes persistants, JWT, email vérifié, activation professionnelle, second facteur email |
| Configuration initiale | Formulaires locaux : nom, naissance, sexe, maladies, allergies et antécédents | Profil, associations aux maladies, historique de santé |
| Accueil et dossier patient | Mélange de blocs descriptifs avec noms, valeurs et compteurs d'exemple et listes locales | Données propres à chaque patient, consultation des suivis |
| Suivi diabète | Glycémie, g/L ou mg/dL ou mmol/L, contexte repas, symptômes | Mesure datée + valeur décimale + unité conservée |
| Suivi hypertension | Systolique, diastolique, fréquence cardiaque | Mesure regroupant trois indicateurs |
| Suivi asthme | Crises et prises entières ; débit expiratoire si déclaré prescrit | Indicateurs numériques, règle de prescription déclarée |
| Historique et courbes | Filtres 7/30/90 jours, courbes par unité, 14 points maximum | API paginée filtrée par date, maladie, contexte ; pas de conversion automatique |
| Traitements | Libellés déclarés localement | Traitements déclarés, dates, posologie textuelle ; aucune prescription automatique |
| Rappels | Libellés locaux, pas de notification réelle | Heure, jours de semaine, fuseau et lien au traitement ; notifications à intégrer |
| Documents | Références de fichiers, sans copie durable | Fichiers privés, types/taille vérifiés, téléchargement authentifié |
| Assistant patient | Formulation guidée, sans modèle IA ; mesures sélectionnées, consentement explicite | Question avec éléments joints appartenant au patient et consentement traçable |
| Modération | Catégorisation, précision, rejet motivé, attribution/réattribution démo | Actions atomiques, annuaire vérifié, historique d'attribution et événements |
| Espace spécialiste | Contexte sélectionné, réponse directe, brouillon et version exacte | Accès par attribution + consentement ; réponses versionnées et validation médicale |
| Statuts patient | Questions, journal, réponse validée, précision, révocation, clôture | Projections filtrées par propriétaire, sans brouillon ni ancienne approbation |
| FAQ | Préparation modérateur, publication spécialiste, recherche maladie/langue | Publication distincte sur source validée, attestation d'anonymisation, revue prévue |
| Français/arabe | Locale, RTL, préférence locale ; texte saisi non traduit | Langue de profil, question et réponse ; toute traduction est une nouvelle révision |
| États hors ligne/erreur/session | Écrans locaux descriptifs | Réponses HTTP et validation ; synchronisation hors ligne future |

## Données locales et exemples

`AppStore` stocke un JSON dans `flutter_secure_storage`, migré depuis
`shared_preferences`. Les listes comprennent `measures`, `requests`, `treatments`,
`reminders`, `documents`, `faq`, `faqPrepared`, `questions`, ainsi que des champs
de formulaire et de sélection. Ce sont des maps dynamiques, pas des modèles
persistants serveur. `patient-demo`, `doctor-demo`, `doctor-demo-2`, les noms,
les numéros professionnels, les dates et compteurs des spécifications sont fictifs.
Ils ne sont pas importés dans la base. Le catalogue contient uniquement maladies
et indicateurs, sans données de patient ni réponse médicale.

## Décision de workflow

Le code et le document de conformité exigent une validation finale par le
spécialiste. Le modérateur ne reçoit pas le texte du brouillon ni les valeurs
médicales. La mise en œuvre suit cette séparation, même si la description générale
de la demande pouvait suggérer une validation médicale par le modérateur.

Une réponse corrigée/traduite ou une attribution modifiée augmente la révision.
Seule une validation de cette révision et de son texte exact rend la réponse
visible. La FAQ ne copie pas automatiquement les échanges privés. Son texte est
préparé séparément, puis relu et publié par le spécialiste auteur de la source.

## Architecture et relations

- `accounts` : utilisateur personnalisé, rôles, challenges email et JWT.
- `medical` : profil, catalogue, patient–maladie, mesures et valeurs, dossier,
  traitements, rappels et documents privés.
- `questions` : questions, éléments partagés, attributions, révisions des réponses,
  journal des actions ; services transactionnels et verrouillage des questions.
- `knowledge` : propositions de FAQ et publication médicale distincte.

User patient 1–1 PatientProfile ; User patient N–N Disease via PatientDisease ;
Measurement N–1 patient et maladie, 1–N MeasurementValue ; Question N–1 patient,
maladie et spécialiste courant, N–N mesures/documents ; Question 1–N Assignment,
Answer et WorkflowEvent ; FAQEntry N–1 Answer source et maladie.

Les profils professionnels sont portés par les champs de `User`, sans table
supplémentaire tant qu'une spécialité suffit. Les mesures sont immuables via
l'API pour que les éléments joints ne changent pas silencieusement. Les demandes
et versions ne peuvent pas être supprimées via l'API.

## Plan réalisé et prochaines intégrations

1. Analyse et contrat métier ; 2. socle Django/PostgreSQL/JWT ; 3. modèles et
migrations ; 4. serializers, permissions et API ; 5. workflow et FAQ ;
6. tests essentiels et documentation.

La connexion Flutter se fera ensuite : authentification, catalogue et profil,
puis mesures, puis questions et espaces professionnels. Aucun remplacement
global du stockage local n'est effectué. Restent des intégrations distinctes :
notifications, passkeys, SMS, IA facultative, extraction documentaire et
synchronisation hors ligne. L'API actuelle utilise l'email pour la connexion et
les codes ; la connexion par téléphone demandera un fournisseur SMS.
