# Bibliothèque documentaire des trois maladies

La bibliothèque professionnelle conserve les textes anglais originaux de MedQuAD.
Ce sont des archives non revalidées médicalement, distinctes des FAQ publiées aux patients.
Aucune traduction automatique, recommandation personnalisée ou attestation médicale n'est créée.

## Provenance

- Corpus : https://github.com/abachaa/MedQuAD
- Révision : `577bd37b96c02d1833b2c9eed2de9f96964e96cb`.
- SHA-256 de l'archive : `161d948f8ce8f82accca1f5769a512dff2a01af2b3004d48f2b3da2758a38a09`.
- Attribution : Asma Ben Abacha et Dina Demner-Fushman, *A Question-Entailment Approach to Question Answering*, 2019.
- Article : https://arxiv.org/abs/1901.08079
- Licence du corpus : https://github.com/abachaa/MedQuAD/blob/master/LICENSE.txt (CC BY 4.0).
- Restrictions MedlinePlus : https://medlineplus.gov/about/using/usingcontent/

Les collections A.D.A.M., médicaments et compléments de MedlinePlus sont exclues.
Collections admissibles : MedlinePlus Health Topics, NIDDK, NHLBI et CDC.
Chaque fiche conserve son URL institutionnelle, le fichier XML, sa révision,
son empreinte de contenu, sa licence et son attribution. Une URL conservée
est une référence historique, pas une garantie que la page est toujours disponible.

## Sélection

Filtrage du sujet principal (`Focus`), et non des mentions incidentes dans les réponses.
Asthme, diabète sucré et hypertension artérielle, y compris leurs complications et sous-types.
Exclusions explicites : diabète insipide, hypotension, hypertension pulmonaire,
aides financières américaines et document ciblant spécifiquement les populations amérindiennes.
L'archive sélectionne 190 fiches : 9 asthme, 164 diabète, 17 hypertension.
Le déséquilibre reflète le corpus original ; aucun contenu n'est inventé pour augmenter les nombres.

## Import reproductible

Depuis la racine :

```powershell
backend/.venv/Scripts/python.exe backend/manage.py migrate
backend/.venv/Scripts/python.exe backend/manage.py import_medquad --dry-run
backend/.venv/Scripts/python.exe backend/manage.py import_medquad
```

La commande télécharge une archive épinglée dans `.local/medquad/`, vérifie
son empreinte puis importe dans une transaction. `--archive chemin.zip` permet
de réutiliser l'archive locale ; la même vérification d'intégrité s'applique.
Les identifiants externes sont uniques. Un deuxième import ne remplace ni ne duplique les fiches.
Il n'y a aucune écriture dans les questions des patients ni dans les FAQ publiées.

## Consultation

Dans l'espace médecin ou modérateur connecté, bouton **Bibliothèque de références**.
Recherche en anglais, filtre par maladie, pagination, texte original dépliable et copie de référence.
API en lecture seule : `/api/v1/reference-library/?disease=asthma&search=symptoms&page=1`.
Accès réservé aux modérateurs et spécialistes vérifiés ; refusé aux patients.
Les administrateurs peuvent aussi consulter ces archives dans Django Admin.

Avant publication aux patients, une revue du contenu contre des recommandations
actuelles et adaptées au contexte marocain, puis une traduction relue et une vraie
validation clinique sont nécessaires. Aucun bouton ne transforme automatiquement
ces références historiques en réponses validées.
