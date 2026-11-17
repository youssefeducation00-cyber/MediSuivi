# Recherches et choix « Autre » — 17 novembre 2026

## Corrections

| Zone | Comportement corrigé |
|---|---|
| Allergies | Les résultats s’affichent pendant la saisie sous forme de liste cliquable, sans devoir ouvrir un menu déroulant. Nombre de résultats, absence de résultat et effacement sont explicites. |
| Allergie non répertoriée | « Autre allergène » ouvre un champ obligatoire, reprend le terme recherché comme proposition modifiable, lui donne le focus et le rend visible. |
| Médicament / parfums | Toutes les options « à préciser » affichent le même champ de nom exact, pas seulement « Autre ». Changer pour une allergie connue ne conserve pas un ancien texte personnalisé caché. |
| Écrans étroits | Marges des fenêtres ajustées et défilement vers le champ personnalisé, vérifiés avec clavier ouvert. |
| Liens familiaux | Choix direct « Autre lien de parenté », champ requis et focus automatique ; les sélections et le texte libre sont restaurés lors d’une modification. |
| Type de diabète | Choisir « Autre » révèle le champ et place le focus ; la validation existante reste obligatoire. |
| Autres maladies / antécédents | Saisie libre obligatoire avec erreur visible si vide, au lieu d’un bouton Enregistrer sans effet apparent. |
| Demandes patient / médecin / modérateur | Champ de recherche effaçable et filtres réinitialisés en même temps que le texte ; recherche normalisée. |
| FAQ locale et connectée | Effacement de recherche ; les anciennes réponses réseau ne remplacent plus les résultats de la requête courante. Recherche des ligatures françaises alignée avec le client. |
| Traitements / rappels | Recherche et effacement existants contrôlés avec les tests d’utilisation. |
| Listes de spécification | Recherche normalisée plutôt qu’une simple comparaison en minuscules ; un état « Aucun résultat » est affiché. |

Les comparaisons ignorent la casse, les accents, les espaces superflus et les diacritiques arabes. Le texte médical original n’est ni réécrit ni traduit automatiquement. Le catalogue d’allergies reste une liste de choix déclaratifs ; une absence de correspondance peut être saisie explicitement et ne vaut pas un avis médical.

## Synchronisation des rubriques du dossier

Deux catégories manquaient à la conversion Flutter/API : `record:Antécédents médicaux` et `record:Autres maladies`. Elles sont désormais sauvegardées et restaurées séparément, avec les bons types serveur. Les anciens éléments présents uniquement dans le cache d’un compte déjà connecté sont repris une seule fois. Un marqueur conservé sur le serveur empêche de réimporter une catégorie délibérément supprimée plus tard. Les enregistrements et versions courants du serveur sont conservés.

Les notes longues conservent leur contenu complet ; seul le libellé de synthèse respecte la limite de 200 caractères de l’API.

Une collision possible des identifiants du circuit de démonstration a également été corrigée : la génération ne dépend plus uniquement de la précision de l’horloge. Cela évite des listes répétées ou une mauvaise association entre deux demandes rapprochées.

## Vérifications

- Scénarios dédiés dans `test/search_choices_regression_test.dart` : résultats visibles FR/AR, recherche sans correspondance, « Autre » obligatoire, médicament, parfums, suppression des anciens détails cachés, famille personnalisée, recherches médecin/modérateur, réponse FAQ tardive et clavier sur petit écran.
- `test/patient_dossier_test.dart` vérifie la sauvegarde/reconnexion des deux nouvelles catégories, la reprise des caches existants, l’absence de doublons et le respect des suppressions ultérieures.
- Le parcours HTTP réel `test/live_auth_test.dart` sauvegarde puis recharge aussi les deux catégories.
- Tests PostgreSQL isolés avec les parcours Flutter réels : **94 tests réussis, aucun ignoré**.

Après recompilation, recharger complètement la page Web pour remplacer une ancienne version du client.
Validation finale : **187 tests Flutter réussis** (7 scénarios conditionnels ignorés), **94 tests PostgreSQL réussis** avec les deux parcours HTTP Flutter, analyse sans erreur et compilation Web réussie. L’API locale a été redémarrée avec le correctif.
