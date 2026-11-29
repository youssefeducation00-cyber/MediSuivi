import '../../core/widgets/ms_search_field.dart';

import 'package:flutter/material.dart';

import '../../core/app_language.dart';

class FamilyHistoryDialog extends StatefulWidget {
  const FamilyHistoryDialog({super.key, this.initial});
  final Map<String, dynamic>? initial;

  @override
  State<FamilyHistoryDialog> createState() => _FamilyHistoryDialogState();
}

class _FamilyHistoryDialogState extends State<FamilyHistoryDialog> {
  final form = GlobalKey<FormState>();
  final disease = TextEditingController();
  final age = TextEditingController();
  final details = TextEditingController();
  final other = TextEditingController();
  final otherAnchor = GlobalKey();
  final otherFocus = FocusNode();
  String? relationship;
  String? side;
  bool surgical = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial == null) return;
    surgical = initial['family_history_type'] == 'surgery';
    final relative = initial['relationship'] as String?;
    const known = [
      'Père',
      'Mère',
      'Frère',
      'Sœur',
      'Grand-père',
      'Grand-mère',
      'Oncle',
      'Tante',
      'Fils',
      'Fille',
      'Autre',
    ];
    relationship = relative == null || known.contains(relative)
        ? relative
        : 'Autre';
    if (relationship == 'Autre') {
      other.text = relative == 'Autre'
          ? initial['other_relationship']?.toString() ?? ''
          : relative ?? '';
    }
    side = initial['family_side'] as String?;
    disease.text = initial['disease']?.toString() ?? '';
    age.text = initial['diagnosis_age']?.toString() ?? '';
    details.text = initial['details']?.toString() ?? '';
  }

  @override
  void dispose() {
    for (final controller in [disease, age, details, other]) {
      controller.dispose();
    }
    otherFocus.dispose();
    super.dispose();
  }

  String t(String fr, String ar) => tr(fr, ar);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      actionsPadding: const EdgeInsets.all(8),
      title: Text(t('Antécédent familial', 'التاريخ المرضي العائلي')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t(
                    'Ajoutez un antécédent médical ou chirurgical par proche.',
                    'أضف سابقة مرضية أو جراحية لكل قريب.',
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('family-relationship:$relationship'),
                  initialValue: relationship,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: t('Lien de parenté *', 'صلة القرابة *'),
                  ),
                  items: [
                    for (final pair in const [
                      ['Père', 'الأب'],
                      ['Mère', 'الأم'],
                      ['Frère', 'الأخ'],
                      ['Sœur', 'الأخت'],
                      ['Grand-père', 'الجد'],
                      ['Grand-mère', 'الجدة'],
                      ['Oncle', 'العم أو الخال'],
                      ['Tante', 'العمة أو الخالة'],
                      ['Fils', 'الابن'],
                      ['Fille', 'الابنة'],
                      ['Autre', 'آخر'],
                    ])
                      DropdownMenuItem(
                        value: pair[0],
                        child: Text(t(pair[0], pair[1])),
                      ),
                  ],
                  validator: (value) => value == null
                      ? t('Choisissez le lien de parenté.', 'اختر صلة القرابة.')
                      : null,
                  onChanged: (value) {
                    setState(() => relationship = value);
                    if (value == 'Autre') {
                      revealFormField(otherAnchor, otherFocus);
                    }
                  },
                ),
                TextButton.icon(
                  key: const ValueKey('family-other-choice'),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(t('Autre lien de parenté', 'صلة قرابة أخرى')),
                  onPressed: () {
                    setState(() => relationship = 'Autre');
                    revealFormField(otherAnchor, otherFocus);
                  },
                ),
                if (relationship == 'Autre') ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    key: otherAnchor,
                    focusNode: otherFocus,
                    controller: other,
                    decoration: InputDecoration(
                      labelText: t(
                        'Précisez le lien de parenté *',
                        'حدد صلة القرابة *',
                      ),
                    ),
                    validator: (value) => value!.trim().isEmpty
                        ? t('Précisez ce lien.', 'حدد صلة القرابة.')
                        : null,
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue:
                      [
                        'Maternelle',
                        'Paternelle',
                        'Non précisée',
                      ].contains(side)
                      ? side
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: t(
                      'Branche familiale (facultatif)',
                      'جهة القرابة (اختياري)',
                    ),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'Maternelle',
                      child: Text(t('Maternelle', 'من جهة الأم')),
                    ),
                    DropdownMenuItem(
                      value: 'Paternelle',
                      child: Text(t('Paternelle', 'من جهة الأب')),
                    ),
                    DropdownMenuItem(
                      value: 'Non précisée',
                      child: Text(t('Non précisée', 'غير محددة')),
                    ),
                  ],
                  onChanged: (value) => side = value,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<bool>(
                  initialValue: surgical,
                  decoration: InputDecoration(
                    labelText: t('Type d’antécédent', 'نوع السابقة'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: false,
                      child: Text(t('Médical', 'مرضي')),
                    ),
                    DropdownMenuItem(
                      value: true,
                      child: Text(t('Chirurgical', 'جراحي')),
                    ),
                  ],
                  onChanged: (value) =>
                      setState(() => surgical = value ?? false),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: disease,
                  decoration: InputDecoration(
                    labelText: surgical
                        ? t('Chirurgie / intervention *', 'الجراحة / التدخل *')
                        : t('Maladie / diagnostic *', 'المرض / التشخيص *'),
                  ),
                  validator: (value) => value!.trim().isEmpty
                      ? t('Renseignez cet antécédent.', 'أدخل هذه السابقة.')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: age,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: t(
                      surgical
                          ? 'Âge à l’intervention (facultatif)'
                          : 'Âge au diagnostic (facultatif)',
                      surgical
                          ? 'العمر عند التدخل (اختياري)'
                          : 'العمر عند التشخيص (اختياري)',
                    ),
                  ),
                  validator: (value) {
                    if (value!.trim().isEmpty) return null;
                    final number = int.tryParse(value.trim());
                    return number == null || number < 0 || number > 130
                        ? t(
                            'Saisissez un âge entre 0 et 130 ans.',
                            'أدخل عمراً بين 0 و130 سنة.',
                          )
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: details,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: t('Précisions (facultatif)', 'تفاصيل (اختياري)'),
                    hintText: t(
                      'Évolution, traitement, complications, informations connues…',
                      'تطور المرض، العلاج، المضاعفات، المعلومات المعروفة…',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Annuler', 'إلغاء')),
        ),
        TextButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            final relative = relationship == 'Autre'
                ? other.text.trim()
                : relationship!;
            Navigator.pop(context, <String, dynamic>{
              'relationship': relative,
              'family_side': side,
              'family_history_type': surgical ? 'surgery' : 'medical',
              'disease': disease.text.trim(),
              'diagnosis_age': int.tryParse(age.text.trim()),
              'details': details.text.trim(),
              'date': DateTime.now().toIso8601String(),
              'text': [
                '$relative${side == null || side == 'Non précisée' ? '' : ' · $side'} : ${disease.text.trim()}${surgical ? ' · ${t('Chirurgie', 'جراحة')}' : ''}',
                if (age.text.trim().isNotEmpty)
                  t(
                    surgical
                        ? 'Intervention à ${age.text.trim()} ans'
                        : 'Diagnostic à ${age.text.trim()} ans',
                    surgical
                        ? 'التدخل في عمر ${age.text.trim()} سنة'
                        : 'التشخيص في عمر ${age.text.trim()} سنة',
                  ),
                if (details.text.trim().isNotEmpty) details.text.trim(),
              ].join('\n'),
            });
          },
          child: Text(t('Enregistrer', 'حفظ')),
        ),
      ],
    );
  }
}
