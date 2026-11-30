# Finalisation technique — 29 novembre 2026

Ce bilan complète les rapports historiques. Il distingue le code livré et les
opérations qui nécessitent encore le serveur de destination.

## Changements livrés

| Domaine | Réalisation |
| --- | --- |
| Frontend et connexion | Le Web release utilise l'API du même domaine HTTPS par défaut. L'URL explicite reste possible ; les adresses contenant identifiants, paramètres ou fragments sont refusées. Les réglages locaux et l'émulateur restent disponibles en développement. |
| Backend | Profil production distinct qui refuse DEBUG, secrets faibles, hôtes génériques, origines non HTTPS, email de démonstration, absence de cache partagé ou d'analyseur antivirus. SMTP chiffré obligatoire. Serveur ASGI Uvicorn avec deux workers. |
| Base et stockage | Configuration de volumes persistants séparés, fichiers privés hors du serveur Web, base et cache non publiés. Rôle PostgreSQL applicatif sans privilèges superutilisateur, distinct du compte d'initialisation. TLS distant avec vérification du nom et du certificat. |
| Sécurité des fichiers | Contrôles communs de format/signature et antivirus pour uploads et documents JSON. Refus des fichiers détectés, erreur 503 si l'analyseur est indisponible, cache court des empreintes saines. Pas de copie médicale envoyée à un antivirus externe public. |
| Exploitation | Compose avec migrations et collecte des statiques avant démarrage, proxy Caddy avec HTTPS, API non root et système de fichiers en lecture seule. Contrôles de disponibilité de PostgreSQL, migrations, Redis et ClamAV. Guide de sauvegarde, conservation et mise en service. |
| Régression corrigée | Le test de la bibliothèque de références attendait d'anciens libellés ; ses assertions correspondent maintenant aux textes actuels. La fixture de dossier utilise une signature PNG synthétique valide plutôt qu'un texte encodé présenté comme une photo. |

## Preuves exécutées

- Suite Flutter complète : **198 réussis, 7 optionnels ignorés**.
- PostgreSQL temporaire isolé : **112 tests réussis, aucun ignoré**, avec les
  clients Flutter exécutés contre le vrai serveur HTTP Django.
- Tests backend rapides SQLite : **107 réussis, 5 optionnels ignorés**.
- Compilation **Flutter Web release** réussie, mode connecté.
- Contrôle Django `check --deploy --fail-level WARNING` : sans problème avec
  un environnement synthétique, sans requête SMTP ni connexion de production.
- Migrations : aucun changement de modèle en attente.
- Dépendances Python installées : `pip check` sans incompatibilité.
- Configuration Caddy validée par son exécutable officiel ; YAML Compose lu et
  vérification de l'absence de ports publiés pour base/cache/API/antivirus.

Les tests antivirus simulent le protocole et les pannes ; aucune analyse avec
un moteur ClamAV réel n'a été exécutée sur ce poste. Docker n'est pas disponible
sur ce poste : l'image et l'ensemble Compose ne sont pas déclarés testés en
conteneurs. Les essais PostgreSQL utilisent le lanceur isolé existant.

## Points restant dépendants de l'environnement réel

- Fournir le serveur, le domaine et les paramètres SMTP ; démarrer et contrôler
  effectivement les conteneurs, certificats, emails et signatures antivirus.
- Chiffrer les volumes chez l'hébergeur, raccorder les alertes et programmer les
  sauvegardes/purges selon la politique retenue ; vérifier une restauration réelle.
  L'outil de sauvegarde existant garde sa limite de prototype à 128 Mio.
- Tester Android/iOS sur appareil, les notifications et les parcours utilisateurs.
- Vérifier réellement les professionnels et faire valider les contenus et
  traductions par le médecin référent. Le fournisseur IA réel reste facultatif.

Aucune donnée locale n'a été migrée ou supprimée, aucun compte réel n'a été
créé et aucun email n'a été envoyé par cette recette. Les mots de passe et
jetons de tests sont temporaires et ne figurent pas dans ce bilan.

Procédure détaillée : [déploiement et exploitation](DEPLOIEMENT.md).
