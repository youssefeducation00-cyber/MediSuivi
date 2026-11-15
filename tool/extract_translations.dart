import 'dart:convert';
import 'dart:io';

import 'package:medsuiviv1/core/ar_catalog.dart';

void main() {
  final strings = <String>{};
  final pattern = RegExp(r"'((?:\\.|[^'\\])*)'");
  for (final file in Directory(
    'lib/features/specs',
  ).listSync().whereType<File>().where((f) => f.path.endsWith('_specs.dart'))) {
    for (final m in pattern.allMatches(file.readAsStringSync())) {
      final text = m.group(1)!.replaceAll(r'\n', '\n');
      if (RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(text) &&
          !text.startsWith('/') &&
          !text.startsWith('package:') &&
          !text.endsWith('.dart') &&
          !text.contains('modern')) {
        strings.add(text);
      }
    }
  }
  Directory('tmp').createSync(recursive: true);
  File('tmp/ui_strings.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(strings.toList()),
  );
  stdout.writeln('Textes uniques : ${strings.length}');
  final untranslated = strings
      .where(
        (s) =>
            arabicText(s) == s &&
            !RegExp(
              r'^(?:[\d\s,./:-]+(?:g/L|mmHg)?|Q-\d+|PRO-\d+|FR|nom@exemple.com|motdepasse)$',
            ).hasMatch(s),
      )
      .toList();
  File(
    'tmp/ui_missing.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(untranslated));
  stdout.writeln('Textes restants : ${untranslated.length}');
}
