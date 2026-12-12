# MedGemma sur iPhone

La cible iOS utilise le modèle GGUF de la version Android. Le chat traite les messages sur l’appareil et garde la conversation en mémoire pendant la session.

Sur un Mac avec Flutter, Xcode et CMake, récupérez le dossier local `android/app/src/main/assets/medgemma_bundle/` et les sources de llama.cpp utilisées par Android (situées dans `C:/lc` sur le poste Windows). Ce dossier de modèle est exclu de Git. Depuis la racine du projet, lancez :

```sh
bash ios/prepare-medgemma.sh /chemin/vers/llama.cpp
flutter pub get
flutter build ios --no-codesign
```

Le script vérifie le SHA-256 du GGUF réassemblé et prépare le framework pour iPhone et simulateur. La compilation iOS requiert ces deux fichiers dans `ios/LocalAI/`. Le modèle embarqué occupe environ 2,49 Go. Cette cible requiert iOS 16.4 ou ultérieur.

Pour installer l’application sur un iPhone, ouvrez `ios/Runner.xcworkspace`, sélectionnez une équipe de signature pour Runner et lancez la cible sur l’appareil. Connectez-vous comme patient, ouvrez le bouton de chat sur l’accueil et envoyez un message. Vérifiez l’affichage progressif de la réponse, l’arrêt et la remise à zéro de la conversation. La validation de la mémoire et des performances se fait sur l’iPhone visé.
