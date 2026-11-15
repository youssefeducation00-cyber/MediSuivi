import 'package:flutter/material.dart';

import '../app_language.dart';
import '../app_store.dart';

class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppStore.instance,
    builder: (context, _) => TextButton(
      onPressed: () async {
        try {
          await AppStore.instance.set('language', isArabic ? 'fr' : 'ar');
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(tx('Échec de sauvegarde.'))));
          }
        }
      },
      child: Text(isArabic ? 'Français' : 'العربية'),
    ),
  );
}
