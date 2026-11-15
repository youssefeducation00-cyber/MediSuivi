import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

class StartupErrorApp extends StatefulWidget {
  const StartupErrorApp({super.key, required this.retry});
  final Future<void> Function() retry;
  @override
  State<StartupErrorApp> createState() => _StartupErrorAppState();
}

class _StartupErrorAppState extends State<StartupErrorApp> {
  bool arabic =
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar';
  bool busy = false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: Locale(arabic ? 'ar' : 'fr'),
    supportedLocales: const [Locale('ar'), Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'تعذر فتح البيانات' : 'Données indisponibles'),
        actions: [
          TextButton(
            onPressed: () => setState(() => arabic = !arabic),
            child: Text(arabic ? 'Français' : 'العربية'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    arabic
                        ? 'تعذر فتح التخزين الآمن أو قراءة البيانات. لم يحذف أي محتوى. تحقق من إعدادات الجهاز ثم أعد المحاولة.'
                        : 'Impossible d’ouvrir le stockage sécurisé ou de lire les données. Aucun contenu n’a été effacé. Vérifiez la configuration de l’appareil puis réessayez.',
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: busy
                        ? null
                        : () async {
                            setState(() => busy = true);
                            await widget.retry();
                            if (mounted) setState(() => busy = false);
                          },
                    child: Text(arabic ? 'إعادة المحاولة' : 'Réessayer'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
