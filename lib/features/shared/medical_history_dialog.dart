import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/allergen_catalog.dart';

class MedicalHistoryDialog extends StatefulWidget {
  const MedicalHistoryDialog({super.key, required this.allergy});
  final bool allergy;
  @override
  State<MedicalHistoryDialog> createState() => _MedicalHistoryDialogState();
}

class _MedicalHistoryDialogState extends State<MedicalHistoryDialog> {
  final form = GlobalKey<FormState>();
  final values = <String, TextEditingController>{};
  String type = 'Chirurgie';
  String? allergen;
  String confirmation = 'Non précisée';
  String query = '';
  String t(String fr, String ar) => tr(fr, ar);
  TextEditingController c(String key) =>
      values.putIfAbsent(key, TextEditingController.new);
  @override
  void dispose() {
    for (final controller in values.values) {
      controller.dispose();
    }
    super.dispose();
  }

  DateTime? parse(String value) {
    final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(value);
    if (match == null) return null;
    final date = DateTime(
      int.parse(match[3]!),
      int.parse(match[2]!),
      int.parse(match[1]!),
    );
    return date.year == int.parse(match[3]!) &&
            date.month == int.parse(match[2]!) &&
            date.day == int.parse(match[1]!)
        ? date
        : null;
  }

  Widget field(
    String key,
    String fr,
    String ar, {
    bool required = false,
    bool date = false,
    bool multiline = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextFormField(
        key: ValueKey(key),
        controller: c(key),
        minLines: multiline ? 2 : 1,
        maxLines: multiline ? 4 : 1,
        decoration: InputDecoration(
          labelText: '${t(fr, ar)}${required ? ' *' : ''}',
          hintText: date ? 'JJ/MM/AAAA' : null,
          suffixIcon: date
              ? IconButton(
                  icon: const Icon(Icons.calendar_month_outlined),
                  tooltip: t('Choisir une date', 'اختيار التاريخ'),
                  onPressed: () async {
                    final today = DateUtils.dateOnly(DateTime.now());
                    final existing = parse(c(key).text);
                    final selected = await showDatePicker(
                      context: context,
                      initialDate:
                          existing != null &&
                              existing.year >= 1900 &&
                              !existing.isAfter(today)
                          ? existing
                          : today,
                      firstDate: DateTime(1900),
                      lastDate: today,
                    );
                    if (selected != null && mounted) {
                      c(key).text =
                          '${selected.day.toString().padLeft(2, '0')}/${selected.month.toString().padLeft(2, '0')}/${selected.year}';
                    }
                  },
                )
              : null,
        ),
        validator: (value) {
          final text = value!.trim();
          if (required && text.isEmpty) {
            return t('Champ requis.', 'هذا الحقل مطلوب.');
          }
          if (date && text.isNotEmpty) {
            final parsed = parse(text);
            if (parsed == null ||
                parsed.year < 1900 ||
                parsed.isAfter(DateTime.now())) {
              return t(
                'Date passée valide requise.',
                'أدخل تاريخاً سابقاً صحيحاً.',
              );
            }
            final start = parse(c('start_date').text);
            if (key == 'end_date' && start != null && parsed.isBefore(start)) {
              return t(
                'La sortie doit suivre l’entrée.',
                'يجب أن يكون الخروج بعد الدخول.',
              );
            }
          }
          return null;
        },
      ),
    );
  }

  Widget dropdown(
    String label,
    Map<String, String> options,
    String? value,
    ValueChanged<String?> change, {
    bool required = false,
    String? identity,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey(identity ?? label),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final entry in options.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(t(entry.key, entry.value)),
            ),
        ],
        onChanged: change,
        validator: required
            ? (value) => value == null
                  ? t('Choisissez une allergie.', 'اختر الحساسية.')
                  : null
            : null,
      ),
    );
  }

  void save() {
    if (!form.currentState!.validate()) return;
    final record = <String, dynamic>{
      'kind': widget.allergy
          ? 'allergy'
          : type == 'Chirurgie'
          ? 'surgery'
          : 'hospitalization',
      if (widget.allergy) 'allergen': allergen,
      if (widget.allergy) 'confirmation': confirmation,
      for (final entry in values.entries)
        if (entry.key != 'search') entry.key: entry.value.text.trim(),
      'date': DateTime.now().toIso8601String(),
    };
    record['text'] = [
      widget.allergy
          ? t(allergen!, allergenCatalog[allergen]!)
          : t(type, type == 'Chirurgie' ? 'جراحة' : 'استشفاء'),
      for (final entry in values.entries)
        if (entry.key != 'search' && entry.value.text.trim().isNotEmpty)
          '${labels[entry.key] ?? entry.key} : ${entry.value.text.trim()}',
      if (widget.allergy) t(confirmation, confirmations[confirmation]!),
    ].join('\n');
    Navigator.pop(context, record);
  }

  static const confirmations = {
    'Non précisée': 'غير محددة',
    'Suspectée': 'مشتبه بها',
    'Confirmée par un professionnel': 'مؤكدة من مختص',
  };
  Map<String, String> get labels => {
    'name': t('Intervention / motif', 'التدخل / السبب'),
    'specific_allergen': t('Allergène précis', 'مسبب الحساسية المحدد'),
    'start_date': t('Date / entrée', 'التاريخ / الدخول'),
    'end_date': t('Sortie', 'الخروج'),
    'facility': t('Établissement / ville', 'المؤسسة / المدينة'),
    'doctor': t('Médecin / service', 'الطبيب / القسم'),
    'reason': t('Diagnostic / indication', 'التشخيص / السبب'),
    'anesthesia': t('Anesthésie', 'التخدير'),
    'complications': t('Complications / suites', 'المضاعفات / التطور'),
    'treatment': t('Traitement / suivi', 'العلاج / المتابعة'),
    'notes': t('Précisions', 'تفاصيل'),
    'reaction': t('Réaction observée', 'الأعراض الملاحظة'),
    'reaction_date': t('Date de réaction', 'تاريخ التفاعل'),
  };

  @override
  Widget build(BuildContext context) {
    final matches = Map<String, String>.fromEntries(
      allergenCatalog.entries.where(
        (e) =>
            e.key == allergen ||
            normalizeAllergen('${e.key} ${e.value}')
                .contains(normalizeAllergen(query)),
      ),
    );
    return AlertDialog(
      title: Text(
        widget.allergy
            ? t('Ajouter une allergie', 'إضافة حساسية')
            : t('Chirurgie / hospitalisation', 'جراحة / استشفاء'),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t(
                    'Renseignez les informations connues. Les champs sans * sont facultatifs.',
                    'أدخل المعلومات المعروفة. الحقول بدون * اختيارية.',
                  ),
                ),
                if (widget.allergy) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      key: const ValueKey('allergy-search'),
                      controller: c('search'),
                      onChanged: (value) => setState(() => query = value),
                      decoration: InputDecoration(
                        labelText: t(
                          'Rechercher une allergie',
                          'البحث عن حساسية',
                        ),
                        suffixIcon: IconButton(
                          tooltip: t('Rechercher', 'بحث'),
                          icon: const Icon(Icons.search),
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            setState(() => query = c('search').text);
                          },
                        ),
                      ),
                    ),
                  ),
                  dropdown(
                    t('Allergène *', 'مسبب الحساسية *'),
                    matches,
                    allergen,
                    (value) => setState(() => allergen = value),
                    required: true,
                    identity: 'allergen:$query',
                  ),
                  if (matches.isEmpty)
                    Text(
                      t(
                        'Aucun résultat. Choisissez « Autre » pour le préciser.',
                        'لا نتائج. اختر «آخر» لتحديده.',
                      ),
                    ),
                  TextButton(
                    onPressed: () => setState(() {
                      query = '';
                      c('search').clear();
                      allergen = 'Autre allergène (à préciser)';
                    }),
                    child: Text(t('Autre allergène', 'مسبب حساسية آخر')),
                  ),
                  if (allergen == 'Autre allergène (à préciser)' ||
                      allergen == 'Médicament (à préciser)')
                    field(
                      'specific_allergen',
                      'Nom exact du produit / médicament',
                      'الاسم الدقيق للمنتج / الدواء',
                      required: true,
                    ),
                  field(
                    'reaction',
                    'Réaction / symptômes observés',
                    'التفاعل / الأعراض الملاحظة',
                    multiline: true,
                  ),
                  field(
                    'reaction_date',
                    'Date de réaction',
                    'تاريخ التفاعل',
                    date: true,
                  ),
                  dropdown(
                    t('Confirmation', 'التأكيد'),
                    confirmations,
                    confirmation,
                    (value) => setState(() => confirmation = value!),
                  ),
                  field(
                    'treatment',
                    'Traitement / conduite prescrite',
                    'العلاج / التعليمات الموصوفة',
                    multiline: true,
                  ),
                ] else ...[
                  dropdown(
                    t('Type de séjour', 'نوع الإقامة'),
                    const {'Chirurgie': 'جراحة', 'Hospitalisation': 'استشفاء'},
                    type,
                    (value) => setState(() => type = value!),
                  ),
                  field(
                    'name',
                    'Intervention / motif d’hospitalisation',
                    'التدخل / سبب الاستشفاء',
                    required: true,
                  ),
                  field(
                    'start_date',
                    'Date de l’intervention / entrée',
                    'تاريخ التدخل / الدخول',
                    date: true,
                  ),
                  field(
                    'end_date',
                    'Date de sortie',
                    'تاريخ الخروج',
                    date: true,
                  ),
                  field(
                    'facility',
                    'Établissement / ville',
                    'المؤسسة / المدينة',
                  ),
                  field('doctor', 'Médecin / service', 'الطبيب / القسم'),
                  field(
                    'reason',
                    'Diagnostic / indication',
                    'التشخيص / السبب',
                    multiline: true,
                  ),
                  if (type == 'Chirurgie')
                    field('anesthesia', 'Type d’anesthésie', 'نوع التخدير'),
                  field(
                    'complications',
                    'Complications / suites',
                    'المضاعفات / التطور',
                    multiline: true,
                  ),
                  field(
                    'treatment',
                    'Traitement de sortie / suivi',
                    'علاج الخروج / المتابعة',
                    multiline: true,
                  ),
                ],
                field(
                  'notes',
                  'Précisions complémentaires',
                  'تفاصيل إضافية',
                  multiline: true,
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
        TextButton(onPressed: save, child: Text(t('Enregistrer', 'حفظ'))),
      ],
    );
  }
}
