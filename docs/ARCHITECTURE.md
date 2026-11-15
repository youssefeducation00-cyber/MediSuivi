# Architecture du prototype connecté

État du 13 novembre 2026. Périmètre adulte : diabète, hypertension et asthme.

```mermaid
flowchart LR
    P[Patient Flutter FR/AR] -->|JWT et consentement| API[Django REST]
    M[Modérateur Flutter + second facteur] --> API
    D[Médecin Flutter vérifié] --> API
    API --> DB[(PostgreSQL)]
    API --> Files[Fichiers privés autorisés]
    API --> Mail[Email de vérification et second facteur]
    API -. traduction facultative .-> AI[API IA configurée]
    DB --> B[Sauvegarde métier chiffrée]
    Files --> B
```

## Circuit de confiance

```mermaid
flowchart TD
    A[Patient : question et sélection] --> B[Serveur : propriétaire et révision du dossier]
    B --> C[Instantané des seules pièces partagées]
    C --> M[Modération : question et statut]
    M -->|Précision| A
    M -->|Rejet motivé| R[Journal patient]
    M -->|Affectation vérifiée| D[Médecin : contexte autorisé]
    D --> E[Rédaction directe]
    D -. consentement IA et texte anonymisé .-> T[Proposition de traduction]
    T --> E
    E --> V[Enregistrement d'une nouvelle version]
    V --> K[Validation du texte et de la révision exacts]
    K --> P[Réponse visible au patient dans sa langue]
    K --> F[Préparation FAQ générale par modérateur]
    F --> H[Validation médicale du texte et des synonymes]
    H --> FAQ[FAQ publiée]
    A -->|Révocation| X[Accès futurs aux pièces et réponses bloqués]
```

## Responsabilités

| Couche | Responsabilité |
|---|---|
| `AuthService` | JWT privés, rafraîchissement sérialisé, protection contre un changement de session, pagination, requêtes et téléchargements authentifiés |
| `AppStore` / `PatientDossier` | Dossier du patient, sauvegarde sérialisée par compte/API, correspondance du profil, collections de mesures/traitements/rappels/documents et préférences |
| `MedicalApi` | Appels métier ; indices de sélection et révision, sans faire confiance aux approbations locales |
| Écrans connectés | États de chargement et d'échec, actualisation, formulaires, affichage des projections autorisées ; aucun retour silencieux au mode démonstration si le serveur échoue |
| Django `questions` | Consentements, instantanés, idempotence, affectations, versions, validation exacte, journal et notifications internes |
| Django `knowledge` | Préparation et publication séparées, synonymes soumis à validation, recherche FR/AR normalisée et pertinence |
| Django `medical` | Dossier, modèles médicaux, documents privés, sauvegarde chiffrée et données fictives de soutenance |

## Modèle de données essentiel

```mermaid
erDiagram
    User ||--o| PatientProfile : possede
    User ||--o{ PatientDisease : suit
    Disease ||--o{ PatientDisease : concerne
    User ||--o{ DossierCollection : sauvegarde
    User ||--o{ Question : soumet
    Disease ||--o{ Question : categorise
    Question ||--o{ Assignment : affectations
    Question ||--o{ Answer : versions
    Question ||--o{ WorkflowEvent : journal
    Answer ||--o{ FAQEntry : source
```

Le médecin et le modérateur sont des rôles de `User`. Une question possède un
spécialiste courant. L'instantané `shared_snapshot` copie uniquement les mesures
et documents choisis depuis le dossier du propriétaire ; les autres champs sont
écartés. Il est réservé au contexte autorisé du spécialiste et aux sauvegardes.

Les modèles typés `Measurement` et `Document` demeurent compatibles avec les
endpoints REST existants. Les écrans de suivi conservent leurs collections de
dossier, et les demandes peuvent partager ces collections sans exposer le
dossier complet. Ce choix privilégie la compatibilité et la conservation des
données du prototype ; un déploiement clinique interopérable demanderait une
normalisation supplémentaire.

## Concurrence et reprise

- La création d'une demande verrouille le patient comme les écritures du dossier. Une révision périmée renvoie 409 au lieu d'attacher d'autres éléments que ceux choisis.
- Une clé UUID de soumission et l'empreinte du contenu empêchent le doublon après reprise réseau. Réutiliser la clé pour un autre contenu renvoie 409.
- Les changements d'affectation, consentement et réponse verrouillent la question. Une validation porte sur le texte et la révision exacts.
- Un appel IA ne conserve pas un verrou pendant le réseau ; le serveur revérifie les droits et la révision avant de retourner la proposition.
- Une erreur de lecture des permissions ne laisse pas le contexte médical précédent affiché. Une révocation bloque les prochains accès ; elle ne retire pas les copies déjà téléchargées.

## Décisions et limites explicites

L'IA est facultative et non configurée par défaut. Le parcours médical direct
fonctionne sans elle. La notification interne s'appuie sur le journal des
questions ; aucune promesse de push ou d'alerte de rappel en arrière-plan n'est
faite. L'environnement local n'est pas un déploiement clinique.

Références techniques de l'intégration facultative :
[Responses API](https://developers.openai.com/api/reference/resources/responses/methods/create),
[contrôles des données API](https://developers.openai.com/api/docs/guides/your-data),
[Fernet](https://cryptography.io/en/latest/fernet/).
