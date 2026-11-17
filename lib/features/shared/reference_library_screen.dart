import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_language.dart';
import '../../core/auth_service.dart';
import '../../core/widgets/ms_search_field.dart';

/// Archival professional references; these are never patient-validated answers.
class ReferenceLibraryScreen extends StatefulWidget {
  const ReferenceLibraryScreen({super.key});

  @override
  State<ReferenceLibraryScreen> createState() => _ReferenceLibraryScreenState();
}

class _ReferenceLibraryScreenState extends State<ReferenceLibraryScreen> {
  List<Map<String, dynamic>> rows = [];
  String query = '', disease = '';
  String? error;
  int page = 1, count = 0, generation = 0;
  bool loading = true, hasNext = false;
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    generation++;
    super.dispose();
  }

  Future<void> load({int requestedPage = 1}) async {
    final ticket = ++generation;
    setState(() {
      loading = true;
      error = null;
      rows = [];
    });
    try {
      final data = await AuthService.instance.api(
        'reference-library',
        method: 'GET',
        query: {'search': query, 'disease': disease, 'page': '$requestedPage'},
      );
      if (!mounted || ticket != generation) return;
      setState(() {
        rows = (data['results'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        count = data['count'] as int;
        page = requestedPage;
        hasNext = data['next'] != null;
        loading = false;
      });
    } catch (e) {
      if (!mounted || ticket != generation) return;
      setState(() {
        loading = false;
        error = uiError(e);
      });
    }
  }

  void search(String value) {
    query = value;
    generation++; // Discard a response for a previous query immediately.
    debounce?.cancel();
    setState(() {
      rows = [];
      loading = true;
      error = null;
    });
    debounce = Timer(const Duration(milliseconds: 350), () => load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Bibliothèque de références', 'مكتبة المراجع')),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          tr(
            'MedQuAD · textes originaux en anglais · CC BY 4.0. Archives à vérifier et à traduire avant toute publication aux patients. Aucune validation médicale MediSuivi à ce stade.',
            'MedQuAD · النصوص الأصلية بالإنجليزية · CC BY 4.0. يجب مراجعتها وترجمتها قبل نشرها للمرضى. لم تتم المصادقة الطبية عليها في MediSuivi.',
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: disease,
          decoration: InputDecoration(labelText: tr('Maladie', 'المرض')),
          items: [
            DropdownMenuItem(
              value: '',
              child: Text(tr('Les trois maladies', 'الأمراض الثلاثة')),
            ),
            DropdownMenuItem(
              value: 'asthma',
              child: Text(tr('Asthme', 'الربو')),
            ),
            DropdownMenuItem(
              value: 'diabetes',
              child: Text(tr('Diabète', 'السكري')),
            ),
            DropdownMenuItem(
              value: 'hypertension',
              child: Text(tr('Hypertension', 'ارتفاع ضغط الدم')),
            ),
          ],
          onChanged: (value) {
            debounce?.cancel();
            setState(() => disease = value ?? '');
            load();
          },
        ),
        const SizedBox(height: 12),
        MsSearchField(
          value: query,
          label: tr('Rechercher en anglais', 'البحث بالإنجليزية'),
          onChanged: search,
          onSubmitted: (_) {
            debounce?.cancel();
            load();
          },
        ),
        const SizedBox(height: 12),
        if (loading)
          const Center(child: CircularProgressIndicator())
        else if (error != null) ...[
          Text(error!),
          TextButton(
            onPressed: () => load(),
            child: Text(tr('Réessayer', 'إعادة المحاولة')),
          ),
        ] else ...[
          Text('$count ${tr('fiches · page', 'بطاقة · صفحة')} $page'),
          if (rows.isEmpty)
            Text(
              tr(
                'Aucun résultat. Essayez un autre terme anglais.',
                'لا توجد نتائج. جرب كلمة إنجليزية أخرى.',
              ),
            ),
          for (final row in rows)
            Card(
              key: ValueKey(row['id']),
              child: ExpansionTile(
                title: Text(row['question'] as String),
                subtitle: Text('${row['source_name']} · ${row['focus']}'),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                childrenPadding: const EdgeInsets.all(16),
                children: [
                  Text(
                    tr(
                      'À vérifier — non publié aux patients',
                      'للمراجعة — غير منشور للمرضى',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SelectableText(row['answer'] as String),
                  const Divider(),
                  SelectableText(
                    '${tr('Source', 'المصدر')} : ${row['source_url']}',
                  ),
                  SelectableText(
                    '${row['attribution']}\n${row['dataset_url']}\n${row['dataset_revision']}\n${row['source_file']}',
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.copy),
                    label: Text(tr('Copier la référence', 'نسخ المرجع')),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(
                          text:
                              '${row['question']}\n${row['source_url']}\n${row['attribution']}\n${row['dataset_url']}\n${row['dataset_revision']}\n${row['source_file']}',
                        ),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr('Référence copiée.', 'تم نسخ المرجع.'),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: page > 1
                    ? () => load(requestedPage: page - 1)
                    : null,
                child: Text(tr('Précédent', 'السابق')),
              ),
              TextButton(
                onPressed: hasNext ? () => load(requestedPage: page + 1) : null,
                child: Text(tr('Suivant', 'التالي')),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}
