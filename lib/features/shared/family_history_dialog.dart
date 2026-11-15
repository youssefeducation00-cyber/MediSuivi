import 'package:flutter/material.dart';

import '../../core/app_language.dart';

class FamilyHistoryDialog extends StatefulWidget {
  const FamilyHistoryDialog({super.key});

  @override
  State<FamilyHistoryDialog> createState() => _FamilyHistoryDialogState();
}

class _FamilyHistoryDialogState extends State<FamilyHistoryDialog> {
  final form = GlobalKey<FormState>();
  final disease = TextEditingController();
  final age = TextEditingController();
  final details = TextEditingController();
  final other = TextEditingController();
  String? relationship;
  String? side;

  @override
  void dispose() {
    for (final controller in [disease, age, details, other]) {
      controller.dispose();
    }
    super.dispose();
  }

  String t(String fr, String ar) => tr(fr, ar);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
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
                    'Ajoutez une maladie par proche. Vous pourrez ajouter plusieurs proches ou maladies.',
                    'أضف مرضاً لكل قريب. يمكنك إضافة عدة أقارب أو أمراض.',
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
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
                  onChanged: (value) => setState(() => relationship = value),
                ),
                if (relationship == 'Autre') ...[
                  const SizedBox(height: 12),
                  TextFormField(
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
                TextFormField(
                  controller: disease,
                  decoration: InputDecoration(
                    labelText: t('Maladie / diagnostic *', 'المرض / التشخيص *'),
                  ),
                  validator: (value) => value!.trim().isEmpty
                      ? t('Renseignez la maladie.', 'أدخل المرض.')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: age,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: t(
                      'Âge au diagnostic (facultatif)',
                      'العمر عند التشخيص (اختياري)',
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
              'disease': disease.text.trim(),
              'diagnosis_age': int.tryParse(age.text.trim()),
              'details': details.text.trim(),
              'date': DateTime.now().toIso8601String(),
              'text': [
                '$relative${side == null || side == 'Non précisée' ? '' : ' · $side'} : ${disease.text.trim()}',
                if (age.text.trim().isNotEmpty)
                  t(
                    'Diagnostic à ${age.text.trim()} ans',
                    'التشخيص في عمر ${age.text.trim()} سنة',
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
