# MediSuivi : implémentation actuelle

**État actuel : 17 novembre 2026.** Le [bilan des améliorations](docs/AMELIORATIONS_2026_11_17.md) décrit la nouvelle page de confidentialité réelle, l’export, le changement de mot de passe, la fermeture et purge à échéance des comptes, la gestion des antécédents/documents et les notifications lues/non lues. Les paragraphes datés ci-dessous sont historiques.

Lot de conformité du 13 novembre 2026 : le circuit connecté patient → modérateur
→ médecin → patient et la FAQ sont maintenant intégrés aux écrans Flutter.
Consentements, pièces sélectionnées, annuaire vérifié, versions exactes,
notifications internes, synonymes FAQ et traduction IA facultative sont contrôlés
par Django. Un jeu fictif de soutenance et une sauvegarde chiffrée sont fournis.
L'IA reste désactivée sans configuration ; les alertes OS de rappel et la mise
en production restent à traiter. Références actuelles : [CONFORMITE.md](CONFORMITE.md),
[guide de soutenance](docs/SOUTENANCE.md) et [architecture](docs/ARCHITECTURE.md).
Les bilans ci-dessous décrivent les étapes antérieures.

Mise à jour du 13 novembre 2026 : refonte visuelle documentée dans
[le benchmark de novembre](docs/BENCHMARK_REDESIGN_2026-11.md). Nouvelle palette,
accueil patient adaptatif, navigation plus contrastée, cartes et états vides
harmonisés, graphiques plus lisibles et bilan présenté sur une surface dédiée.
Les données personnelles, mesures, traitements, rappels, documents, questions
et préférences sont maintenant conservés dans le dossier du compte. La sauvegarde
des questions ne constitue pas leur transmission aux professionnels : le circuit
inter-rôles reste à connecter. Les bilans plus anciens ci-dessous sont historiques.

Mise à jour du 12 novembre 2026. Le profil, les maladies, les allergies et les
antécédents familiaux/chirurgicaux sont connectés à Django depuis les écrans
existants. Le dossier est récupéré à chaque connexion. Les enregistrements sont
atomiques et contrôlés par révision. Un conflit demande une reconnexion pour
récupérer la version courante. Les étapes du dossier et les détails du suivi sont
également conservés sur le serveur.

Les anciennes données du compte sont importées lors de la première intégration,
avec priorité aux champs serveur déjà renseignés et copie locale de récupération.
Les mesures, traitements, rappels, documents et questions restent locaux à cette
étape. Les bilans historiques ci-dessous décrivent les étapes précédentes.

Vérification de ce lot. 127 tests Flutter réussis, 6 scénarios optionnels ignorés
dans la suite ordinaire. 56 tests Django/PostgreSQL réussis, sans scénario ignoré,
avec le client Flutter sur HTTP réel et les écritures concurrentes du dossier.
Analyse Flutter et schéma OpenAPI validés. Compilation Web debug réussie avec
l'API locale. Migration appliquée à la base de développement et API redémarrée.

Seconde vérification du 12 novembre. Correction de la conversion des anciens
antécédents pour conserver leur type, libellé, note, date et identifiant après
l'ajout d'un élément. Le texte affiché reprend la note courante du serveur.
Un dossier déjà connecté reste exclu de l'import initial. Une sauvegarde
confirmée par le serveur reste réussie si l'écriture du cache local échoue.
Le profil affiche son stockage dans le compte en mode connecté.
Les 39 tests Flutter ciblés passent, ainsi que les 56 tests PostgreSQL avec
le parcours HTTP réel enrichi pour ajouter un antécédent depuis AppStore et
vérifier la conservation des anciens éléments après reconnexion.

Authentification réelle activée par défaut (11 novembre 2026) : inscription avec
confirmation du mot de passe, vérification du compte et connexion réutilisable.
Les erreurs d'authentification s'affichent en rouge dans le formulaire.
La démonstration exige maintenant `--dart-define=DEMO_MODE=true`.

Lot du 11 novembre 2026 : bilan patient FR/AR sur 7/30/90 jours, rappels restant
aujourd'hui, compteurs d'actions déclarées et bilan de consultation copiable.
Analyse, benchmark et priorités : [BENCHMARK_ANALYSIS.md](BENCHMARK_ANALYSIS.md).
Les données médicales restent locales ; aucune notification système n'est ajoutée.

Authentification connectée à Django : inscription, vérification email, connexion,
JWT, second facteur modérateur, récupération du mot de passe et déconnexion.
Voir [AUTH_INTEGRATION.md](AUTH_INTEGRATION.md) pour démarrer les deux services.
Validation : 86 tests Flutter, 45 tests Django/PostgreSQL avec le test HTTP réel,
analyse sans erreur et compilation Web réussie.
Les données médicales restent locales, séparées par compte et par API ; les bilans
ci-dessous décrivent les lots antérieurs à cette connexion.

Le document de référence pour les exigences F01 à F09 et les limites restantes est [CONFORMITE.md](CONFORMITE.md).

Améliorations d’utilisation : calendrier pour les mesures, filtres d’historique,
recherche des rappels/traitements et recherche FR/AR normalisée. Voir
[USABILITY_IMPROVEMENTS.md](USABILITY_IMPROVEMENTS.md). La suite actuelle passe
72 tests Flutter ; le stockage existant est conservé.

Affichage des boutons : contrôle des 60 pages/routes à trois largeurs, dans les
deux langues et avec trois tailles de texte. Voir [BUTTON_DISPLAY_REVIEW.md](BUTTON_DISPLAY_REVIEW.md).
La suite actuelle comprend 66 tests Flutter, avec corrections du suivi, des
sélecteurs et de l’écran d’erreur de démarrage.

Vérification du 4 novembre 2026 : quatre erreurs supplémentaires reproduites et
corrigées dans l’accueil, les mesures, les courbes et le sélecteur d’heure.
Voir [ERROR_REVIEW.md](ERROR_REVIEW.md). Cette version passe 45 tests Flutter
et 44 tests Django/PostgreSQL.

Mise à jour du 3 novembre 2026 : gestion structurée des rappels et traitements,
suivi des actions et historique, corrections du stockage et du suivi des mesures.
Voir [CARE_PLAN.md](CARE_PLAN.md). Vérification du lot : 41 tests Flutter et
44 tests Django/PostgreSQL ; le frontend reste local.

L’espace médecin dispose désormais d’écrans dédiés : demandes attribuées avec
compteurs et filtres, détail, contexte des seules mesures jointes, rédaction FR/AR,
validation du texte exact, publication FAQ distincte et profil de démonstration.
La sélection de la demande suit la navigation entre les écrans. Les demandes
attribuées à un autre médecin ou sans consentement actif restent masquées.
Ces écrans utilisent encore le circuit local, sans connexion à Django ni à un
fournisseur IA. Les tests widget couvrent le parcours de validation et l’affichage
arabe sur mobile. Vérification de cette version : analyse Flutter sans problème
et 41 tests Flutter réussis. La revue visuelle et les adaptations de la maquette sont documentées dans [FIGMA_REVIEW.md](FIGMA_REVIEW.md).

Le chat patient a été remplacé par un assistant de formulation de questions conformément au cahier des charges. Il ne présente aucune réponse médicale directe de l’IA. Une demande passe par la modération puis le médecin de démonstration, qui valide le texte exact avant affichage. Toute correction ou traduction impose une nouvelle validation.

La version actuelle fonctionne localement avec des identités fictives. Aucun message ne part vers un professionnel réel. Les rôles et le code modérateur sont une simulation ; ce ne sont pas des comptes sécurisés ni une vraie 2FA.

Les mesures couvrent le diabète, l’hypertension et l’asthme. Les données sont conservées via flutter_secure_storage ; les anciennes préférences sont migrées. Le choix des mesures jointes et le consentement sont explicites. Les traitements et rappels restent locaux ; les documents sont référencés sans copie durable ni extraction IA.

AI_CHAT_URL n’est plus utilisé dans l’espace patient. Une future intégration IA devra produire un brouillon dans l’espace médecin, rester invisible au patient et respecter la validation de la version exacte et de chaque traduction. Aucune clé de fournisseur ne doit être incluse dans Flutter.

Vérifications : flutter analyze, flutter test --no-pub et flutter build web --no-pub. Les tests utilisent un stockage sécurisé simulé ; ils ne remplacent pas les essais natifs sur appareil ni une recette de sécurité.

L’interface complète est disponible en français et en arabe, avec sélecteur sur chaque page, locale Flutter native, direction RTL et préférence persistante. Les textes saisis par les utilisateurs ne sont pas traduits automatiquement ; chaque version médicale reste soumise à validation. Les tests de localisation couvrent tous les écrans sur une largeur mobile de 360 pixels, le changement de langue pendant une saisie et les erreurs en arabe.

Les écritures locales simultanées sont sérialisées. Une erreur de lecture au démarrage propose de réessayer sans effacer les données.

Avant utilisation réelle : service d’authentification, contrôle des droits côté serveur, vraie 2FA, notifications, synchronisation, sauvegardes et validation clinique des contenus dans chaque langue. Voir le tableau de conformité pour le détail.
