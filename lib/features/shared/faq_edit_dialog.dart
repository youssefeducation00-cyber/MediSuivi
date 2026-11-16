import 'package:flutter/material.dart';

import '../../core/app_language.dart';

/// Edits remain inside the dialog until the server accepts the new revision.
class FaqEditDialog extends StatefulWidget {
  const FaqEditDialog({super.key, required this.entry, required this.onSave});
  final Map<String, dynamic> entry;
  final Future<void> Function(Map<String, dynamic>) onSave;

  @override
  State<FaqEditDialog> createState() => _FaqEditDialogState();
}

class _FaqEditDialogState extends State<FaqEditDialog> {
  final form = GlobalKey<FormState>();
  late final question = TextEditingController(
    text: widget.entry['question'] as String,
  );
  late final answer = TextEditingController(
    text: widget.entry['answer'] as String,
  );
  late final synonyms = TextEditingController(
    text: (widget.entry['synonyms'] as List? ?? []).join(', '),
  );
  late String language = widget.entry['language'] as String;
  bool attested = false, busy = false;
  String? error;

  @override
  void dispose() {
    question.dispose();
    answer.dispose();
    synonyms.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !attested || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onSave({
        'question': question.text.trim(),
        'answer': answer.text.trim(),
        'language': language,
        'anonymized': true,
        'synonyms': synonyms.text
            .split(RegExp('[,،]'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = uiError(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: Text(tr('Modifier la FAQ', 'تعديل السؤال الشائع')),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'La version modifiée sera masquée aux patients jusqu’à sa validation par le médecin.',
                    'ستُخفى النسخة المعدلة عن المرضى حتى يصادق عليها الطبيب.',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: question,
                  enabled: !busy,
                  maxLength: 4000,
                  minLines: 1,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: tr('Question générale', 'سؤال عام'),
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? tr('Question requise', 'السؤال مطلوب')
                      : null,
                ),
                TextFormField(
                  controller: answer,
                  enabled: !busy,
                  maxLength: 12000,
                  minLines: 4,
                  maxLines: 10,
                  decoration: InputDecoration(
                    labelText: tr('Réponse générale', 'إجابة عامة'),
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? tr('Réponse requise', 'الإجابة مطلوبة')
                      : null,
                ),
                TextFormField(
                  controller: synonyms,
                  enabled: !busy,
                  maxLength: 1600,
                  decoration: InputDecoration(
                    labelText: tr(
                      'Synonymes séparés par une virgule',
                      'مرادفات مفصولة بفاصلة',
                    ),
                  ),
                ),
                DropdownButtonFormField<String>(
                  initialValue: language,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('Langue du contenu', 'لغة المحتوى'),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'fr', child: Text('Français')),
                    DropdownMenuItem(value: 'ar', child: Text('العربية')),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() => language = value!),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: attested,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => attested = value == true),
                  title: Text(
                    tr(
                      'J’ai vérifié l’anonymisation du contenu.',
                      'تحققت من إزالة البيانات الشخصية.',
                    ),
                  ),
                ),
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: Text(tx('Annuler')),
        ),
        FilledButton(
          onPressed: busy || !attested ? null : save,
          child: Text(tr('Soumettre au médecin', 'إرسال إلى الطبيب')),
        ),
      ],
    ),
  );
}
