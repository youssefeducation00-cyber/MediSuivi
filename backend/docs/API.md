# Contrat API REST MediSuivi v1

Base : `/api/v1/`. JSON pour les corps, sauf upload document multipart.
Authentification : `Authorization: Bearer <access>`.
Dates : ISO 8601, avec fuseau pour les filtres temporels. Les erreurs renvoient
400 (validation), 401 (authentification), 403 (rôle), 404 (objet hors périmètre),
429 (limitation), 503 (service email indisponible). Les listes utilisent `{count,next,previous,results}`, 30 entrées
par page ; `?page=2` pour la suite.

Swagger : `/api/docs/`, schéma : `/api/schema/` (authentification requise).
Le fichier `backend/openapi.yaml` est consultable sans serveur.

## Comptes

| Méthode | Route sous `/api/v1/auth/` | Corps / effet |
|---|---|---|
| POST | `register/` | email, password, privacy_notice_accepted=true et privacy_notice_version obligatoires pour le patient ; first_name/last_name/phone/language facultatifs ; compte patient inactif, retourne id et challenge_id |
| POST | `professional-register/` | mêmes champs + specialty et professional_number ; activation administrative nécessaire |
| POST | `verify/` | challenge_id, code à 6 chiffres ; vérifie email |
| POST | `resend-code/` | email ; renvoie un challenge_id si éligible, invalide les anciens codes |
| POST | `login/` | email, password ; JWT patient/spécialiste, ou challenge_id et mfa_required pour modérateur |
| POST | `mfa/verify/` | challenge_id, code ; retourne access et refresh modérateur |
| POST | `refresh/` | refresh ; access et nouveau refresh, ancien refresh blacklisté |
| POST | `logout/` | refresh du compte connecté ; blacklist, HTTP 204 |
| POST | `password-reset/` | email ; nouveau challenge si compte existant |
| POST | `password-reset/confirm/` | challenge_id, code, password ; modifie le mot de passe |
| GET/PATCH | `me/` | profil de compte ; seuls prénom, nom, téléphone, langue modifiables |
| GET | `specialists/` | annuaire minimisé des spécialistes vérifiés ; réservé modérateur |

Les codes ne figurent jamais dans les réponses API. SMTP doit être configuré.
Le rôle envoyé lors d'une inscription est ignoré ; le serveur crée un patient.
Les modifications de rôle, vérification ou disponibilité passent par l'administration.
Une réinitialisation du mot de passe invalide également les codes en attente,
y compris les codes du second facteur. La rotation d'un refresh est sérialisée :
deux utilisations simultanées du même jeton ne créent pas deux nouvelles sessions.

## Suivi et dossier

| Route sous `/api/v1/` | Méthodes | Accès |
|---|---|---|
| `profile/` | GET, PUT, PATCH | Patient ; birth_date, sex, blood_group, height_cm, weight_kg |
| `diseases/`, `diseases/{id}/` | GET | Tous les comptes authentifiés |
| `indicators/`, `indicators/{id}/` | GET | Catalogue ; filtre `?disease=diabetes` |
| `patient-diseases/`, `patient-diseases/{id}/` | GET, POST, PUT, PATCH, DELETE | Patient propriétaire ; disease, diagnosed_on, subtype, active, peak_flow_prescribed |
| `measurements/` | GET, POST | Patient propriétaire |
| `measurements/{uuid}/` | GET | Patient propriétaire ; valeurs immuables |
| `health-history/`, `health-history/{id}/` | GET, POST, PUT, PATCH, DELETE | Patient ; kind allergy/history/surgery/other, label, note, occurred_on |
| `treatments/`, `treatments/{id}/` | GET, POST, PUT, PATCH, DELETE | Patient ; traitement déclaré |
| `reminders/`, `reminders/{id}/` | GET, POST, PUT, PATCH, DELETE | Patient ; heure et récurrence, aucun push |
| `documents/` | GET, POST multipart | Patient ; label, kind prescription/lab/report, file |
| `documents/{uuid}/` | GET, DELETE | Patient propriétaire |
| `documents/{uuid}/download/` | GET | Fichier privé, patient propriétaire |

Exemple mesure après association du patient à la maladie :

```json
{
  "disease": 1,
  "measured_at": "2026-10-09T08:30:00+01:00",
  "context": "À jeun",
  "symptoms": "",
  "values": [{"indicator": 1, "value": "1.0800", "unit": "g/L"}]
}
```

Les IDs ci-dessus sont illustratifs : lire le catalogue, ne pas coder les IDs en dur.
Historique : `?disease=diabetes&from=2026-10-01T00:00:00%2B01:00&to=2026-10-09T23:59:59%2B01:00`.
Filtre context disponible. Le caractère `+` du fuseau doit être encodé en `%2B`
dans la query string. Les décimaux sont retournés comme chaînes JSON.
Hypertension exige systolique, diastolique et fréquence ; asthme exige crises et
prises entières, et débit si déclaré prescrit. Ne pas confondre validation de
saisie et décision médicale.

Exemple rappel :

```json
{"label":"Mesure du soir","time":"20:00:00","weekdays":[0,1,2,3,4,5,6],"timezone":"Africa/Casablanca","enabled":true}
```

`treatment` est facultatif et doit appartenir au même patient. 0 = lundi.
Un document non joint à une demande peut être supprimé ; le fichier privé est
supprimé après validation de la transaction. Un document déjà joint est conservé.
Si un fichier référencé manque au stockage, le téléchargement retourne 404.

## Questions et workflow

| Méthode | Route | Rôle / effet |
|---|---|---|
| POST | `questions/` | Patient ; text, disease, language, consent=true, measurements=[uuid], documents=[uuid] |
| GET | `questions/`, `questions/{uuid}/` | Patient : ses demandes ; spécialiste : attribuées avec consentement ; modérateur : vue minimisée |
| POST | `questions/{uuid}/moderate/` | Modérateur ; operation clarify/reject/assign/categorize |
| POST | `questions/{uuid}/clarify/` | Patient ; text, seulement en clarification |
| POST | `questions/{uuid}/revoke/` | Patient ; corps vide, partage révoqué |
| POST | `questions/{uuid}/close/` | Patient ; corps vide, demande répondue uniquement |
| GET | `questions/{uuid}/context/` | Spécialiste attribué ; seules mesures/documents sélectionnés et brouillon courant |
| GET | `questions/{uuid}/documents/{document_uuid}/` | Spécialiste attribué ; fichier sélectionné uniquement |
| POST | `questions/{uuid}/draft/` | Spécialiste attribué ; text, language fr/ar, crée une nouvelle révision |
| POST | `questions/{uuid}/validate/` | Spécialiste attribué ; revision, text exact |
| GET | `questions/{uuid}/faq-source/` | Modérateur ; ID de réponse source validée, sans son texte médical |

Statuts : `submitted`, `clarification`, `rejected`, `assigned`, `review`,
`answered`, `closed`. Filtre `?status=assigned`, recherche `?search=mot`.
Le champ `approved` est nul pour le modérateur et pour une version non validée
ou révoquée. `?language=ar` masque une réponse qui n'est pas validée en arabe.
Une traduction est une nouvelle révision ; aucune traduction automatique.

Modération :

```json
{"operation":"clarify","detail":"À quel moment par rapport au repas ?"}
```

```json
{"operation":"assign","specialist_id":3}
```

```json
{"operation":"categorize","disease_id":1}
```

Clarification/rejet exigent un motif. La catégorisation doit rester compatible
avec les mesures jointes et retire l'attribution actuelle. Une réaffectation
annule la version courante. Demandes rejetées, répondues et clôturées ne peuvent
plus être modérées. Le spécialiste peut corriger une réponse répondue, ce qui la
remet en validation ; une demande clôturée ne peut plus être rédigée.

Validation :

```json
{"revision":2,"text":"Le texte exact précédemment enregistré dans le brouillon."}
```

Le serveur verrouille la question pour vérifier la version et le texte dans la
même transaction que l'enregistrement de la validation.

## FAQ

| Méthode | Route | Rôle / effet |
|---|---|---|
| GET | `faq/`, `faq/{id}/` | Authentifié ; contenus publiés non échus, sans lien privé |
| GET | `reference-library/`, `reference-library/{id}/` | Références MedQuAD en lecture seule. Le paramètre `language` prend `en` (original), `fr` ou `ar`. Les traductions automatiques sont en attente de révision. |
| POST | `faq-proposals/` | Modérateur ; proposition anonymisée à partir d'une source validée |
| GET | `faq-proposals/`, `faq-proposals/{id}/` | Modérateur ; spécialiste auteur pour ses propositions avec consentement actif |
| POST | `faq-proposals/{id}/publish/` | Spécialiste auteur de la réponse source ; version exacte et attestation |
| POST | `faq-proposals/{id}/revise/` | Modérateur ; modification d’une FAQ publiée ou en attente, avec nouvelle validation obligatoire |

Préparation :

```json
{"source":1,"disease":1,"question":"Question générale anonymisée","answer":"Réponse générale à relire","language":"fr","anonymized":true,"review_on":"2027-01-09"}
```

Publication :

```json
{"revision":1,"question":"Question générale anonymisée","answer":"Réponse générale à relire","language":"fr","anonymized":true}
```

La validation de la réponse privée n'est jamais une publication automatique.
Recherche FAQ : `?search=glycémie&disease=diabetes&language=fr`.
Le modérateur prépare un texte général distinct ; il ne reçoit pas la réponse
privée via `faq-source/`. Pour corriger une FAQ, envoyer à `revise/` les champs
`revision`, `question`, `answer`, `language`, `anonymized` et `synonyms`.
La version doit être actuelle, la source encore autorisée et le contenu anonymisé.
La révision augmente et la FAQ est retirée de la liste publique jusqu’à une nouvelle
publication par le médecin. Une version périmée est refusée sans modifier le contenu.

Flutter : le patient accède à `/patient/faq` depuis l’onglet FAQ ou le raccourci
« FAQ médicale » de son accueil. Le modérateur retrouve les versions publiées et
les propositions en attente dans `/moderator/faq`, avec un bouton de modification.
# Dossier patient connecté

## Circuit connecté issu du dossier

`POST /api/v1/questions/submit-from-dossier/` reçoit `client_request_id` (UUID),
`dossier_revision`, `disease` (code), `text`, `language`, `consent`,
`measurement_indices`, `document_indices` et le consentement IA facultatif
`ai_assistance_consent` (false par défaut). Les indices désignent les listes du
dossier sauvegardé du patient authentifié. Le serveur verrouille le patient,
vérifie la révision et copie uniquement les éléments sélectionnés. Un indice
périmé renvoie 409 ; une unité/date/contenu invalide renvoie 400. La même clé avec
le même contenu restitue la demande existante ; une clé réutilisée autrement
renvoie 409.

Le contexte spécialiste ajoute `dossier_measurements` et `dossier_documents`
aux pièces typées existantes. `GET /questions/{id}/snapshot-documents/{index}/`
télécharge une pièce sélectionnée, avec les mêmes contrôles de consentement et
d'affectation. Aucune pièce ou réponse privée n'est fournie au modérateur.

`GET /questions/notifications/` renvoie les 200 derniers événements destinés au
patient authentifié, sans brouillon médical. Il s'agit de notifications internes,
pas de push ni d'alertes de rappel en arrière-plan.

La FAQ expose les `synonyms` approuvés. Les propositions et leur publication
incluent la même liste exacte. La recherche normalise les accents et diacritiques
FR/AR et classe les entrées par correspondance avec question, réponse et synonymes.

`POST /questions/{id}/translate/` : spécialiste affecté seulement ; champs `text`,
`language` et `anonymized`. Le consentement IA distinct et le consentement général
doivent être actifs. La proposition `text` retournée porte `requires_validation=true` ;
elle n'est ni sauvegardée comme réponse ni approuvée. Sans clé/modèle configuré,
le serveur renvoie 503 et la réponse directe reste disponible. Les droits et la
révision sont revérifiés après l'appel fournisseur. Limite : 20 demandes IA/heure
par compte via le throttle dédié.

Le schéma exporté `openapi.yaml` reste la référence exhaustive des contrats.

`GET /api/v1/dossier/` renvoie `revision`, `profile`, `diseases` (codes),
`history` et `collections`. L'accès exige un compte patient authentifié.

`collections` conserve les listes Flutter `treatments`, `reminders`,
`documents`, `reminderEvents`, `measures`, `questions`, `requests` et
`preferences`, y compris leurs identifiants et champs
structurés. Le PATCH ne remplace que les listes fournies ; une liste vide
enregistre une suppression. Les données sont isolées par compte et utilisent
la même révision que le dossier. Le client importe une liste locale existante
uniquement si cette collection est absente du serveur, puis la recharge depuis
le compte. Les photos capturées et le contenu des nouveaux fichiers importés
sont conservés. Les fichiers importés sont limités à 10 Mo chacun, et une
écriture de collections à 24 Mo. Les anciennes références de fichiers doivent
être réimportées pour conserver aussi leur contenu. Les préférences comprennent
la langue, les consentements, les filtres et les formulaires du dossier ;
les formulaires d'authentification sont exclus. Les questions sont conservées
sans déclencher leur transmission à un professionnel.

`PATCH /api/v1/dossier/` exige la révision lue et accepte les sections modifiées.
Le profil comprend l'identité, les coordonnées, les données générales,
`onboarding_route` et `tracking_details`. Les antécédents réutilisent
`HealthHistory`, avec `details` pour conserver les champs structurés des
formulaires. Une section omise est conservée. Une liste `history` fournie
remplace les antécédents du compte. La liste de maladies fournie doit être non
vide et utilise les associations existantes, avec désactivation des maladies
retirées. Toute erreur de validation annule la transaction entière.

Une révision périmée renvoie HTTP 409. Le client récupère la version courante
avant une nouvelle modification. Les écritures via les endpoints individuels
du profil, des maladies et des antécédents incrémentent également la révision.


### Déclarations d’absence dans le dossier

`PATCH /api/v1/dossier/` conserve les déclarations dans `collections.preferences[0]` :
`noKnownDiseases` (aucune des maladies proposées), `noKnownAllergies`,
`noMedicalHistory`, `noFamilyHistory`, `noSurgicalHistory`, `noOtherDiseases`,
`noCurrentTreatments`. Les valeurs sont des booléens explicites.

Une liste `diseases: []` exige `noKnownDiseases: true` dans les préférences finales du dossier.
Les déclarations d’absence contradictoires avec les maladies, antécédents ou traitements sont rejetées.
Pour ajouter une information après une déclaration d’absence, envoyer l’information et la déclaration à `false` dans la même mise à jour atomique.
Le client Flutter le fait automatiquement et exige une information ou une déclaration d’absence pour chaque rubrique avant de poursuivre l’onboarding.


### Notice données personnelles (patient)

À l’inscription patient, `privacy_notice_accepted` doit valoir `true` et `privacy_notice_version` doit correspondre à `09-08-2026-11-17-v2`. Une version périmée ou un accord manquant est refusé (400). L’heure d’acceptation provient du serveur ; `privacy_notice_accepted_at` et la version sont consultables via `/auth/me/` et non modifiables via PATCH. Les comptes existants ne reçoivent aucune acceptation rétroactive. La migration `accounts.0002` ajoute ces deux champs ; elle a été appliquée à la base locale.

Cette acceptation concerne le compte et le dossier de suivi. Les consentements de partage d’une demande et d’assistance IA restent séparés. La notice est informative et ne constitue pas une attestation de conformité ou d’autorisation CNDP. Le contact est Youssef.ISSAM@emines.um6p.ma. La durée prévue est celle de l’utilisation de l’application, puis quatre ans après suppression du compte. L’identité du responsable, l’hébergement et la référence CNDP restent à compléter avant mise en service réelle. La nécessité de cette conservation doit être justifiée ; La fermeture du compte et la purge à échéance sont implémentées ; l’exploitant doit programmer l’exécution régulière de `purge_expired_accounts --execute`.


### Gestion du compte et notifications — 17 novembre

Les routes patient `/auth/privacy/`, `/auth/data-export/`, `/auth/change-password/`, `/auth/delete-account/`, `/auth/revoke-sharing/` et `/questions/read-notifications/` sont documentées dans le [bilan actuel](../../docs/AMELIORATIONS_2026_11_17.md) et le schéma OpenAPI. La fermeture révoque les partages et les sessions puis conserve le dossier jusqu’à `purge_after`. Les champs de cycle de vie ne sont pas modifiables depuis `/auth/me/`. L’export ne contient aucun jeton ni brouillon médical privé. Les notifications exposent `is_read`.
