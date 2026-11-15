import 'package:flutter/material.dart';

import '../app_language.dart';
import '../app_store.dart';

/// AppBar leading content follows the locale's start edge (FR left, AR right).
class NavigationButtons extends StatelessWidget {
  const NavigationButtons({super.key, required this.route});

  final String route;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (Navigator.of(context).canPop()) const BackButton(),
      IconButton(
        tooltip: tr('Accueil', 'الرئيسية'),
        onPressed: () => goHome(context, route),
        icon: const Icon(Icons.home_outlined),
      ),
    ],
  );
}
