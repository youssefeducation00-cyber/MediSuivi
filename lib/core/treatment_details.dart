import 'app_language.dart';

const treatmentDetailLabels = <String, List<String>>{
  'ingredient': ['Principe actif (DCI)', 'المادة الفعالة'],
  'strength': [
    'Dosage / concentration (ex. mg, mg/ml)',
    'التركيز (مثلاً ملغ، ملغ/مل)',
  ],
  'form': ['Forme (comprimé, sirop, injection…)', 'الشكل (قرص، شراب، حقنة…)'],
  'route': ['Voie d’administration', 'طريقة الاستعمال'],
  'dose': ['Quantité par prise et unité', 'الكمية في كل جرعة والوحدة'],
  'frequency': ['Fréquence prescrite', 'وتيرة الاستعمال الموصوفة'],
  'schedule': ['Horaires / moments de prise', 'أوقات الاستعمال'],
  'startDate': ['Date de début', 'تاريخ البداية'],
  'endDate': ['Date de fin prévue', 'تاريخ النهاية المتوقع'],
  'duration': [
    'Durée prescrite / traitement au long cours',
    'المدة الموصوفة / علاج طويل الأمد',
  ],
  'indication': ['Maladie / indication', 'المرض / سبب العلاج'],
  'prescriber': ['Médecin prescripteur / service', 'الطبيب الواصف / القسم'],
  'instructions': [
    'Consignes de prise / lien avec les repas',
    'تعليمات الاستعمال / العلاقة بالوجبات',
  ],
  'sideEffects': ['Effets indésirables observés', 'الآثار الجانبية الملاحظة'],
  'notes': ['Précisions complémentaires', 'تفاصيل إضافية'],
};

String treatmentDetailLabel(String key) {
  final pair = treatmentDetailLabels[key]!;
  return tr(pair[0], pair[1]);
}

DateTime? treatmentDate(String value) {
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(value);
  if (match == null) return null;
  final d = int.parse(match[1]!),
      m = int.parse(match[2]!),
      y = int.parse(match[3]!);
  final date = DateTime(y, m, d);
  return y >= 1900 && date.day == d && date.month == m && date.year == y
      ? date
      : null;
}

void validateTreatmentDetails(Map<String, String> details) {
  for (final entry in details.entries) {
    if (!treatmentDetailLabels.containsKey(entry.key) ||
        entry.value.length > 2000) {
      throw ArgumentError('Détail de traitement invalide');
    }
  }
  for (final key in ['startDate', 'endDate']) {
    if ((details[key] ?? '').trim().isNotEmpty &&
        treatmentDate(details[key]!.trim()) == null) {
      throw ArgumentError('Date de traitement invalide');
    }
  }
  final start = treatmentDate(details['startDate'] ?? '');
  final end = treatmentDate(details['endDate'] ?? '');
  if (start != null && end != null && end.isBefore(start)) {
    throw ArgumentError('La fin du traitement doit suivre son début');
  }
}
