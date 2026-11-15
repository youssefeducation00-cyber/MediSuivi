# Analyse et benchmark MediSuivi — 11 novembre 2026

## Périmètre et méthode

Revue du routage Flutter, du stockage et de l'authentification, des parcours
patient/médecin/modérateur, du suivi, des rappels, des contrats Django et de la
documentation existante. Comparaison documentaire avec les sites officiels des
produits ci-dessous ; aucun essai de leur application ni mesure de performance
comparative. Ce document ne constitue pas un audit de sécurité exhaustif.

## Benchmark fonctionnel

| Référence officielle | Fonction documentée | Conséquence pour MediSuivi |
|---|---|---|
| [Medisafe](https://medisafe.com/download-the-app) | Gestion des médicaments et aide des proches | Rendre les tâches quotidiennes plus visibles ; accès aidant à prévoir avec consentement et droits serveur |
| [Rapports Medisafe](https://app.medisafe.com/tips/keep-track-of-your-progress/android/?lang=en) | Rapport destiné au médecin | Ajouter un bilan descriptif préparant la consultation |
| [Export mySugr](https://www.mysugr.com/support/en/can-i-import-and-export-data) | Export des données du carnet en CSV | Prioriser la portabilité ; première livraison en texte copiable, CSV/PDF restant à développer |
| [Carnet mySugr](https://www.mysugr.com/en-us/diabetes-app/) | Mesures avec contexte (repas, activité, etc.) | Conserver les contextes et unités dans le bilan ; ne pas agréger des unités hétérogènes |
| [Bearable](https://bearable.app/symptom-tracker/) | Journal de symptômes | Réutiliser les symptômes déjà saisis dans le journal plutôt que multiplier les formulaires |

## Diagnostic de l'application

| Domaine | Constat dans le code | Priorité |
|---|---|---|
| Navigation | Routes centralisées dans `app.dart`, contrôle du rôle et pages spécialisées ; nombreux écrans déclaratifs dans `features/specs` | Garder le contrôle de rôle sur toute nouvelle route |
| Authentification | `AuthService` gère JWT, refresh sérialisé, stockage sécurisé, API HTTPS en release ; `DEMO_MODE` est vrai par défaut | Désactiver explicitement la démo pour une recette connectée |
| Données | `AppStore` sérialise les écritures, sépare les comptes et migre l'ancien stockage | Synchronisation serveur prioritaire avant usage multiappareil |
| Suivi | Trois maladies, unités et contexte, historique filtré et courbes ; dates invalides écartées | Rassembler les données pour la consultation sans diagnostic automatique |
| Traitements | CRUD local, liens traitement/rappel et historique des actions | Ne jamais déduire une prise d'une absence de saisie |
| Rappels | Horaires locaux, jours ouvrés et occurrence unique ; aucune notification système | Intégration native à prévoir avec permissions, fuseaux et tests appareil |
| Questions | Le patient formule une demande et choisit les mesures ; validation locale du texte exact | Brancher les parcours à l'API avant une communication réelle avec un médecin |
| Django | Endpoints médicaux et workflow transactionnel existent ; filtrage propriétaire et contrôle du spécialiste dans les services | Ajouter un client médical et des tests de bout en bout, avec stratégie de conflit et migration des données locales |
| Documents | Références locales sans copie durable côté Flutter ; endpoints serveur distincts | Relier upload, téléchargement privé et gestion de suppression |
| FR/AR | Locale, RTL et traductions centralisées ; texte médical traduit soumis à validation | Couvrir aussi chaque nouvel écran en petit format |
| Documentation | Plusieurs nombres de tests et états d'intégration historiques coexistent | Lire les résultats du lot courant ; ne pas traiter un ancien bilan comme l'état actuel |

## Fonctionnalités livrées

- Accès « Mon bilan et mes rappels du jour » depuis l'accueil patient.
- Route protégée `/patient/summary`, interface française/arabe.
- Périodes de 7, 30 et 90 jours calendaires, incluant le premier jour à minuit
  et excluant les dates invalides et futures.
- Nombre de mesures, nombre de jours renseignés et compteurs des actions
  explicitement effectuées/ignorées. Aucun pourcentage d'observance déduit.
- Liste triée des rappels restant aujourd'hui, respectant les jours ouvrés,
  la désactivation, la configuration et les actions déjà enregistrées.
- Bilan avec traitements actifs et journal des mesures, unités, contexte et
  symptômes. Aperçu sélectionnable, copie volontaire après avertissement de
  confidentialité, retour de succès ou d'erreur.
- Aucun envoi automatique ni modification du dossier existant.
- Correction de treize libellés de démonstration absents du catalogue arabe.

## Vérifications du lot

- `flutter analyze` : aucune erreur détectée.
- `flutter build web --no-pub` : compilation réussie.
- Six nouveaux tests : bornes de période, dates illisibles/futures, tri,
  week-end, rappels désactivés/terminés, événements explicites, affichage mobile
  FR/AR, changement de période et refus d'un autre rôle.
- Ces six tests et les quatorze tests d'authentification passent ensemble avec
  `--dart-define=DEMO_MODE=false` (20 tests réussis).
- Les sept tests de localisation passent après correction du catalogue.
- La suite de démonstration lancée avant la correction a terminé avec 82 tests
  réussis, un échec de catalogue corrigé puis revérifié, et un test HTTP ignoré.
  Les contrôles de boutons couvrent trois largeurs, deux langues et trois tailles
  de texte. La suite complète n'a pas été relancée après cette correction limitée
  au catalogue ; les sept tests de localisation ont été relancés avec succès.
- La première suite globale lancée avec la configuration par défaut a échoué :
  six scénarios d'authentification nécessitaient le mode connecté et un contrôle
  de catalogue a révélé les libellés corrigés. Le guide `AUTH_INTEGRATION.md`
  distingue maintenant les commandes pour les deux modes.
- Le test HTTP réel Flutter/Django nécessite son runner et sa base temporaires ;
  il n'a pas été exécuté dans ce lot. Aucun nouveau test backend n'est revendiqué.

## Suite recommandée, par ordre

1. **Synchronisation médicale** : contrat serveur, identifiants stables, migration
   locale, erreurs réseau, conflits, révocation de session et consentement.
2. **Notifications natives** : demandes de permissions, fuseaux, replanification,
   redémarrage et essais Android/iOS ; ne pas annoncer les rappels locaux comme
   des alarmes système.
3. **Documents durables et exports de fichiers** : téléchargement privé,
   aperçu, suppression, export CSV/PDF à la demande et gestion de la destination.
4. **Rendez-vous et aidants** : modèle serveur, périmètre de lecture, invitation
   acceptée et révocation ; aucune connexion à l'agenda ou invitation automatique.
5. **Accessibilité et recette appareil** : lecteur d'écran, texte agrandi,
   clavier, RTL, reprise après suspension et données volumineuses.

Ces lots demandent des développements distincts. Ils ne sont pas présentés comme
implémentés par l'ajout du bilan. Les interactions médicamenteuses, seuils d'alerte
et recommandations thérapeutiques exigent des sources et une validation clinique
adaptées ; ils ne sont pas déduits d'un simple benchmark produit.
