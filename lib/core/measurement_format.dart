import 'app_language.dart';

String measurementDay(String raw) {
  final date = DateTime.tryParse(raw);
  if (date == null) return tr('Date inconnue', 'تاريخ غير معروف');
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';
}

String measurementLabel(Map<String, dynamic> measure) {
  String valueLabel(dynamic value, dynamic unit) {
    final label = '$value $unit';
    return isArabic ? '\u2066$label\u2069' : label;
  }

  final values = measure['values'];
  if (values is Map) {
    final valid = values.entries.where(
      (e) =>
          e.key is String &&
          e.value is Map &&
          e.value['value'] is num &&
          (e.value['value'] as num).isFinite &&
          e.value['unit'] is String &&
          (e.value['unit'] as String).trim().isNotEmpty,
    );
    if (valid.isEmpty) return tr('Mesure incomplète', 'قياس غير مكتمل');
    return valid
        .map(
          (e) =>
              '${metricLabel(e.key as String)} : ${valueLabel(e.value['value'], e.value['unit'])}',
        )
        .join('\n');
  }
  if (measure['value'] is! num || !(measure['value'] as num).isFinite) {
    return tr('Mesure incomplète', 'قياس غير مكتمل');
  }
  return valueLabel(measure['value'], measure['unit'] ?? 'g/L');
}
