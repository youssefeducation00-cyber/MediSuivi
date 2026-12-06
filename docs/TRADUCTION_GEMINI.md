# Traduction Gemini — 30 novembre 2026

Le backend accepte désormais deux fournisseurs, sélectionnés explicitement.
OpenAI reste disponible ; aucun repli automatique ne transmet un texte à un
second fournisseur. Flutter utilise la même API Django et ne reçoit aucune clé.

## Configuration

Dans `backend/.env` pour le développement :

```dotenv
MEDISUIVI_AI_PROVIDER=gemini
GEMINI_API_KEY=votre_cle_privee
GEMINI_MODEL=gemini-3.5-flash-lite
```

Redémarrer le backend après toute modification. En production, renseigner ces
variables dans `deploy/.env` ; le Compose les transmet uniquement à Django.
Le fichier `.env` est ignoré par Git et exclu de l'image Docker.

Une clé partagée dans une conversation ou une capture doit être remplacée dans
AI Studio, puis dans le fichier local. Ne pas la recopier dans ce document.

## Utilisation

Le patient doit accepter séparément l'assistance IA pour sa demande. Le médecin
affecté choisit la langue et un texte anonymisé, confirme l'anonymisation puis
demande une proposition. Le service reçoit uniquement ce texte et les consignes
de traduction : pas de dossier complet, document, outil ou historique de chat.
La clé utilise l'en-tête `x-goog-api-key`, jamais un paramètre de l'URL.

Les réponses vides, tronquées, bloquées ou mal formées sont refusées. Les erreurs
d'authentification, de quota ou de réseau donnent une erreur 503 sans afficher
la clé ni la réponse interne du fournisseur. La rédaction directe reste possible.
Les pensées éventuelles du modèle ne sont pas reprises dans la traduction.
La proposition n'est ni enregistrée comme réponse ni publiée automatiquement :
la validation médicale d'une version exacte reste obligatoire.

L'appel est un `generateContent` ponctuel. Cela ne signifie pas que Google
n'applique aucune rétention : les conditions du palier gratuit prévoient une
utilisation possible des contenus pour l'amélioration des produits. Réserver
ce palier aux essais fictifs ; examiner les conditions du fournisseur avant des
données réelles. Le consentement seul ne remplace pas cette vérification.

## Vérifications

- Essais réels effectués avec des textes fictifs, français vers arabe et arabe
  vers français, incluant une négation et une valeur `5 mg`.
- Ces essais prouvent la connexion et une réponse du modèle, pas une validation
  clinique générale, une garantie de quota futur ou un coût nul permanent.
- Tests de contrat Gemini : requête texte seule, clé hors URL, filtrage des
  pensées, refus des réponses incomplètes/bloquées, erreurs 401/403/429/500 et
  absence d'appel pour une configuration ou une entrée invalide.
- Les settings de tests ordinaires effacent les clés réelles héritées de `.env`.

Références officielles : [generateContent](https://ai.google.dev/api/generate-content),
[clés Gemini](https://ai.google.dev/gemini-api/docs/api-key),
[tarifs et traitement des contenus](https://ai.google.dev/gemini-api/docs/pricing).

## Lecture et traduction des photos

Activer `GEMINI_PHOTO_OCR_ENABLED=True` dans `backend/.env` en développement ou
dans `deploy/.env` pour le service déployé, avec un modèle Gemini compatible avec
les images. Redémarrer Django après modification. La fonction est désactivée par défaut.

Dans l’espace patient, sélectionner **Lire et traduire** après avoir pris une
photo ou en ouvrant une image dans **Documents**. Choisir le français ou l’arabe
puis confirmer l’envoi de cette photo à Google Gemini. Le service accepte les
images JPEG et PNG jusqu’à 10 Mo. Le résultat contient la transcription et une
proposition de traduction à comparer à la photo, en particulier pour les noms,
les chiffres et les unités. La traduction est masquée si le contrôle détecte
des chiffres modifiés. Les résultats sont affichés dans la fenêtre et ne sont
pas enregistrés automatiquement dans le dossier.

Ce parcours transmet les pixels de la photo sélectionnée. Il est distinct de
l’aide à la traduction du texte anonymisé qui ne transmet aucune image.
Utiliser des photos fictives pour les essais. Vérifier les conditions du
fournisseur et de l’hébergement avant d’activer l’envoi de photos médicales réelles.
