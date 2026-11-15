# Conformité MediSuivi V1.1 — état du 13 novembre 2026

Référence : `Cahier_des_charges_MediSuivi_V1_1_mise_en_page.pdf`, sections 3.1,
3.2, 3.3, 4 et 6.1, retrouvé dans les téléchargements de l'utilisateur. Les
versions « MediSuivi (2) » reprennent le même périmètre V1.1.

Cette matrice décrit des fonctions et des preuves vérifiables. Elle ne garantit
ni une note pédagogique, ni une validation clinique ou une conformité de production.

## Exigences fonctionnelles

| ID | État et réalisation | Preuves principales | Limites et validation humaine |
|---|---|---|---|
| F01 — comptes, rôles, multi-pathologies | Authentification Django/JWT, mots de passe hachés, vérification email, récupération, second facteur modérateur, professionnels vérifiés par administration ; dossier multi-pathologies | `test/auth_service_test.dart`, `backend/tests/test_api.py`, tests HTTP réels | En local, emails affichés dans les journaux si le backend console est choisi. SMTP réel et vérification des justificatifs à organiser avant exploitation. |
| F02 — consentement et minimisation | Le patient sélectionne les seules mesures et les seuls documents partagés. Le serveur lit son dossier à la révision indiquée, conserve un instantané immuable et contrôle l'affectation et le consentement à chaque accès/téléchargement. Révocation immédiate des accès futurs | `backend/tests/test_connected_workflow.py`, `test/connected_workflow_test.dart`, test HTTP réel | La révocation ne peut pas effacer une copie déjà téléchargée par le destinataire. Le modérateur ne reçoit ni pièces médicales, ni brouillon, ni réponse privée. |
| F03 — mesures, contrôles, historique et graphiques | Diabète, hypertension, asthme ; date, unité, contexte et symptômes ; compteurs entiers ; débit expiratoire si déclaré prescrit ; filtres 7/30/90 jours ; validation serveur des mesures partagées ; sauvegarde du compte | `test/error_regressions_test.dart`, `test/health_summary_test.dart`, `backend/tests/test_connected_workflow.py` | Les graphiques affichent au plus 14 valeurs, sans mélanger les unités. Les indicateurs et règles cliniques restent à faire valider par le médecin référent. Les collections du dossier conservent le format Flutter ; elles ne constituent pas un référentiel clinique interopérable. |
| F04 — rappels configurables | Heure, récurrence quotidienne/jours ouvrés/une fois, lien à un traitement prescrit, activation, édition, suppression, historique déclaré ; sauvegarde et rechargement depuis le compte | `test/care_plan_test.dart`, `test/patient_dossier_test.dart`, test HTTP réel | Les notifications internes concernent les mises à jour des demandes. Les alertes système de rappel en arrière-plan/push ne sont pas implémentées : cette partie reste partielle. |
| F05 — assistant de questions et suivi | Assistant guidé FR/AR, sélection des mesures/documents, consentement, soumission réelle et reprise du statut depuis le serveur. Clé d'idempotence pour éviter une deuxième demande après une reprise réseau | `test/connected_workflow_test.dart`, `backend/tests/test_connected_workflow.py`, `test/live_workflow_test.dart` | Aucun envoi des anciennes demandes de démonstration n'est déclenché automatiquement. Les anciens fichiers référencés sans contenu doivent être réimportés avant partage. |
| F06 — modération | File réelle, catégorisation, demande de précision, rejet motivé, affectation/réaffectation à un spécialiste vérifié et disponible, journal de statuts ; refus d'une catégorie incompatible avec les mesures jointes | `backend/questions/services.py`, tests serveur et HTTP réels | La disponibilité et la vérification des professionnels sont gérées par l'administration. Aucun médecin fictif n'est utilisé en mode connecté. |
| F07 — réponse et validation | Contexte autorisé, rédaction directe, version exacte contrôlée côté serveur, correction/traduction invalidant l'approbation précédente ; proposition IA corrigeable ou rejetable, invisible au patient avant enregistrement et validation | `backend/tests/test_connected_workflow.py`, `test/connected_workflow_test.dart`, test HTTP réel | L'assistance IA est désactivée sans configuration. Son contrat réseau est testé par simulacre ; aucun appel payant ni dossier réel n'a été envoyé pendant les tests. La relecture clinique est humaine. |
| F08 — FAQ | Préparation générale séparée de l'échange privé ; source validée actuelle ; attestation d'anonymisation et détection de certains identifiants ; publication du texte, de la langue et des synonymes exacts après validation ; recherche normalisée FR/AR et classement par pertinence ; filtre maladie/langue | `backend/knowledge/`, tests serveur et HTTP réels | Une expression régulière ne prouve pas une anonymisation complète. Les noms et détails indirectement identifiants doivent être vérifiés humainement. Une FAQ réellement anonymisée déjà publiée reste générale après révocation de l'échange privé. |
| F09 — bilinguisme et traduction | Interface FR/AR, RTL, langue conservée, contenus filtrés par langue ; traduction IA facultative d'un texte anonymisé choisi par le médecin, avec consentement distinct du patient et nouvelle validation obligatoire | `test/localization_test.dart`, `backend/tests/test_ai_assistance.py`, galerie connectée | API et modèle à configurer explicitement par l'opérateur pour un essai fournisseur réel. Le contenu médical traduit doit être validé par le médecin référent. Aucun entraînement de modèle n'est effectué par l'application. |

## Les six critères de recette du cahier des charges

| Critère (§6.1) | Contrôle réalisé |
|---|---|
| Dates, unités, symptômes conservés ; graphiques corrects | Rechargement depuis un cache vide, contrôles des trois pathologies, tests des unités et des dates, captures des graphiques |
| Accès non autorisés refusés et second facteur modérateur | Tests avec autre patient, autre médecin, modérateur sans contexte médical, JWT et challenge à usage unique ; essai HTTP réel |
| Aucun brouillon/traduction médicale non validé au patient | Projections serveur distinctes ; état local falsifié ignoré ; propositions IA non enregistrées comme réponses |
| Correction après validation exige une nouvelle approbation | Révision incrémentée et approbation masquée immédiatement après sauvegarde de la correction, contrôlées en HTTP réel |
| FAQ anonyme et recherche FR/AR | Contrôle automatique de certains identifiants, attestation et publication exacte, synonymes/accentuation/diacritiques testés ; anonymisation complète à relire humainement |
| Panne IA ne bloque pas la réponse directe | Échec fournisseur simulé, puis rédaction et validation directe réussies |

## Sécurité, sauvegarde et environnement

- Le client Flutter refuse une API HTTP en version release. L'environnement de développement utilise localhost ; HTTPS, SMTP et hôtes/origines doivent être configurés au déploiement.
- Les droits restent décidés par Django, pas par le rôle ou les approbations sauvegardés dans le navigateur. Les collections de sauvegarde des anciennes demandes ne servent jamais de source d'autorité au circuit connecté.
- Les contrôles de consentement, de révision et d'affectation sont répétés après un appel IA et lors de chaque téléchargement. Le traitement IA nécessite deux accords : consentement facultatif du patient et confirmation d'anonymisation du médecin.
- Les secrets IA restent côté serveur. La requête utilise `store=false`, aucun outil, et uniquement le texte sélectionné par le médecin. Ce réglage n'est pas une garantie d'absence de toute rétention chez le fournisseur ; ses conditions et la base juridique du traitement doivent être validées par l'opérateur.
- `backup_medisuivi` exporte la base métier et les fichiers privés dans une archive chiffrée et authentifiée, sans dump en clair sur disque. Vérification d'intégrité et restauration d'une fixture testées en base isolée. L'outil est limité à 128 Mio de données pour le prototype. Il ne remplace pas une politique de sauvegarde de production.
- Le chiffrement du volume PostgreSQL et du stockage de fichiers en exploitation n'est pas mis en place par cette modification. Les mécanismes de chiffrement du poste/hébergeur, les clés, la supervision et les restaurations opérationnelles doivent être organisés.
- Le stockage local utilise `flutter_secure_storage`. Sur le Web, HTTPS, la sécurité du navigateur et les protections contre les scripts malveillants restent nécessaires.

## Livrables et preuves

- [Guide de soutenance et recette](docs/SOUTENANCE.md).
- [Rapport de recette exécutée](docs/RECETTE_CONFORMITE.md).
- [Architecture et choix techniques](docs/ARCHITECTURE.md).
- [Benchmark et refonte](docs/BENCHMARK_REDESIGN_2026-11.md).
- Jeu fictif reproductible : `manage.py seed_defense_demo --confirm-local`, seulement en DEBUG, sans remplacement de comptes existants.
- Spécification REST : `backend/openapi.yaml` et `/api/docs/`.
- Les entretiens patients, leur synthèse réelle et l'accord du médecin référent ne sont pas inventés. Une trame de validation est fournie dans le guide.

Le mode démonstration local historique reste explicitement accessible avec
`DEMO_MODE=true`. En mode authentifié, les écrans utilisent le circuit serveur.
