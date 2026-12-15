# MediSuivi

Application de suivi patient en **Flutter**, API **Django REST / PostgreSQL**, interface **français / arabe**.

Le parcours relie patient, modérateur et médecin : questions avec pièces choisies, affectation, réponse médicale validée et FAQ anonymisée. Le dossier conserve les maladies, antécédents, allergies, traitements, mesures et documents du compte.

Les améliorations du 17 novembre 2026 ajoutent la gestion des données personnelles : export, changement de mot de passe, fermeture du compte, révocation des partages, conservation puis purge à échéance, modification des antécédents et notifications lues/non lues.

- [Bilan actuel et limites](docs/AMELIORATIONS_2026_11_17.md)
- [Installation et API backend](backend/README.md)
- [Connexion Flutter / Django](AUTH_INTEGRATION.md)
- [État des exigences](CONFORMITE.md)
- [Historique d’implémentation](IMPLEMENTATION.md)

## Démarrer sur ce poste

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/start_backend.ps1
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1/
```

Le backend local conserve sa configuration existante ; les codes email sont écrits dans les journaux si l’envoi console est configuré. La démonstration locale est disponible explicitement avec `--dart-define=DEMO_MODE=true`.

Sur Android, activez le débogage USB et autorisez le PC. La commande suivante démarre ou réutilise Django, établit le tunnel USB et vérifie la connexion depuis le téléphone. Relancez-la après une reconnexion USB. Si plusieurs téléphones sont branchés, ajoutez `-DeviceId <identifiant-android>`.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/connect_android.ps1
flutter devices
flutter run -d <identifiant-android>
```

Pour une application Android distribuée, renseignez l’adresse HTTPS de l’API avec `--dart-define=API_BASE_URL=https://votre-serveur/api/v1/`.

## Vérifier

```powershell
flutter analyze --no-pub
flutter test --no-pub
backend/.venv/Scripts/python.exe backend/manage.py test tests --settings=config.test_settings
```

Les notifications de rappel s’activent depuis **Mes rappels** sur Android et iPhone. Sur Android, l’autorisation des alarmes exactes permet le déclenchement à l’heure prévue. Les paramètres SMTP et les formalités de mise en exploitation restent à configurer. Aucune donnée clinique réelle ni autorisation CNDP n’est fournie par le dépôt.
