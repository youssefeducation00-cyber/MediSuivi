# Avancement vérifié au 13 novembre 2026

Actualisation après le lot de conformité : le circuit connecté et la FAQ sont
désormais intégrés. Les limites de démonstration indiquées dans le bilan initial
ci-dessous sont historiques. L'état actuel, les preuves et les limites restantes
sont dans [CONFORMITE.md](CONFORMITE.md) et [le guide de soutenance](docs/SOUTENANCE.md).

## Fonctionnalités présentes

- Identité visuelle MediSuivi : nouveau logo vectoriel et icônes des plateformes.
- Interface Flutter en français et arabe, navigation patient, médecin et modérateur.
- Authentification Django : inscription, vérification, connexion, restauration de session, récupération du mot de passe et second facteur modérateur.
- Dossier patient : identité, coordonnées, date de naissance, sexe, groupe sanguin, taille, poids, pathologies, antécédents, allergies et paramètres de suivi.
- Sauvegarde du compte : mesures, traitements, rappels, historique des actions, documents, questions et préférences. Import des anciennes collections locales encore disponibles.
- Suivi diabète, hypertension et asthme : saisie, historique, graphiques et bilan patient.
- Contenu des nouveaux documents importés et photos conservé ; téléchargement des fichiers importés. Les anciennes références doivent être réimportées.

## Limites importantes

- Le stockage des questions dans le dossier n'est pas une transmission aux professionnels. Les écrans de modération, de réponse médicale et de FAQ utilisent encore le circuit de démonstration. Les endpoints métier existent côté Django mais leur connexion aux écrans reste à terminer.
- Les collections du dossier sont des sauvegardes de l'état Flutter ; elles ne remplacent pas l'intégration des endpoints métier de mesures, traitements et rappels pour les échanges entre rôles.
- Pas de notifications système, d'IA ni d'extraction documentaire connectées.
- Les conflits de révision exigent une reconnexion ; pas de synchronisation automatique hors ligne.
- Environnement de développement local ; mise en production et livraison native non vérifiées dans ce contrôle.
- Aucun renseignement personnel réel n'a été inventé ou ajouté au compte. Le formulaire « Mon profil » permet leur saisie et leur sauvegarde.

## Vérifications de ce contrôle

- `flutter analyze` : aucun problème détecté.
- Suite Flutter complète : 133 tests réussis, 6 tests optionnels ignorés.
- Compilation web debug avec authentification réelle et API locale : réussie.
- Django : contrôle système sans erreur ; migrations médicales 0001 à 0004 appliquées à la base locale.
- Tests backend SQLite : 58 scénarios, 54 réussis et 4 ignorés (tests optionnels). Les tests PostgreSQL/concurrence et HTTP Flutter réel ne sont pas validés par cette exécution.

Les anciens bilans dans IMPLEMENTATION.md et CONFORMITE.md décrivent des étapes antérieures ; ce document précise l'état vérifié aujourd'hui.
