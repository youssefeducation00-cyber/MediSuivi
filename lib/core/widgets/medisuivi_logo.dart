import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The heart represents care; its pulse draws the MediSuivi initial.
class MediSuiviLogo extends StatelessWidget {
  const MediSuiviLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/figma/medisuivi_logo.svg',
    width: size,
    height: size,
    semanticsLabel: 'MediSuivi',
  );
}
