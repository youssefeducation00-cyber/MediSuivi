import 'dart:io';

/// One-time migration of presentation arguments. Does not alter model keys.
void main() {
  for (final path in [
    'lib/features/shared/spec_screen.dart',
    'lib/features/shared/screen_runtime.dart',
    'lib/core/widgets/ms_components.dart',
    'lib/core/widgets/ms_bottom_nav.dart',
  ]) {
    var source = File(path).readAsStringSync();
    source = source.replaceAll(
      RegExp(r'\bconst (?=(?:Text\(|Padding\(|MsInfoCard\(|Column\())'),
      '',
    );
    final edits = <({int start, int end, String text})>[];
    final matches = RegExp(r'\bText\(').allMatches(source).toList();
    for (final match in matches) {
      final start = match.end;
      var depth = 0;
      String? quote;
      var escaped = false;
      var end = start;
      for (; end < source.length; end++) {
        final ch = source[end];
        if (quote != null) {
          if (escaped) {
            escaped = false;
            continue;
          }
          if (ch == r'\') {
            escaped = true;
            continue;
          }
          if (ch == quote) quote = null;
          continue;
        }
        if (ch == "'" || ch == '"') {
          quote = ch;
          continue;
        }
        if (ch == '(' || ch == '[' || ch == '{') {
          depth++;
          continue;
        }
        if (ch == ')' && depth == 0) break;
        if (ch == ')' || ch == ']' || ch == '}') {
          depth--;
          continue;
        }
        if (ch == ',' && depth == 0) break;
      }
      final argument = source.substring(start, end).trim();
      if (argument.startsWith('tx(')) continue;
      edits.add((start: start, end: end, text: 'tx($argument)'));
    }
    for (final edit in edits.reversed) {
      source = source.replaceRange(edit.start, edit.end, edit.text);
    }
    if (!source.contains("import '../../core/app_language.dart';") &&
        !source.contains("import '../app_language.dart';")) {
      source =
          "import '${path.startsWith('lib/core/') ? '../app_language.dart' : '../../core/app_language.dart'}';\n$source";
    }
    source = source
        .replaceAll('hintText: block.subtitle', 'hintText: tx(block.subtitle)')
        .replaceAll('hintText: b.subtitle', 'hintText: tx(b.subtitle)')
        .replaceAll(
          'initialValue: block.value',
          'initialValue: block.value == null ? null : tx(block.value)',
        )
        .replaceAll("tooltip: 'Accueil'", "tooltip: tx('Accueil')")
        .replaceAll(
          "tooltip: 'Changer d’espace (démo)'",
          "tooltip: tx('Changer d’espace (démo)')",
        );
    if (path.endsWith('screen_runtime.dart')) {
      source = source
          .replaceAll('Text(text)', 'Text(tx(text))')
          .replaceAll('text: b.obscure', 'text: b.obscure');
      source = source.replaceAll('hintText: key ==', 'hintText: key ==');
    }
    File(path).writeAsStringSync(source);
  }
}
