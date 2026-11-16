import '../../core/widgets/ms_page.dart';
import '../../core/widgets/ms_components.dart';
import '../specs/screen_spec.dart';

import 'package:flutter/material.dart';

import '../../core/app_store.dart';
import '../../core/app_language.dart';
import '../../core/search_text.dart';
import 'faq_edit_dialog.dart';

class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key});
  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  String query = '';
  String disease = 'Tout';
  late String language = isArabic ? 'ar' : 'fr';
  String? _interfaceLanguage;
  Future<void> edit(Map<String, dynamic> entry, {bool pending = false}) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FaqEditDialog(
        entry: entry,
        onSave: (values) async {
          final store = AppStore.instance;
          if (store.role != 'moderator') throw StateError('Accès refusé');
          final question = values['question'] as String;
          final answer = values['answer'] as String;
          if (RegExp(r'\S+@\S+|\+?\d[\d\s.-]{7,}\d|Q-\d+')
              .hasMatch('$question $answer ${values['synonyms']}')) {
            throw StateError('Supprimez les identifiants');
          }
          bool matches(Map<String, dynamic> row) =>
              row['question'] == entry['question'] &&
              row['answer'] == entry['answer'] &&
              row['language'] == entry['language'] &&
              row['disease'] == entry['disease'];
          if (pending) {
            await store.editList(
              'faqPrepared',
              (rows) => [
                for (final row in rows)
                  matches(row) ? {...row, ...values} : row,
              ],
            );
          } else {
            final id =
                entry['id']?.toString() ??
                'faq-${DateTime.now().microsecondsSinceEpoch}';
            await store.add('faqPrepared', {
              ...entry,
              ...values,
              'replaces': id,
              'at': DateTime.now().toIso8601String(),
            });
            await store.editList(
              'faq',
              (rows) => [
                for (final row in rows)
                  matches(row) ? {...row, 'id': id, 'validated': false} : row,
              ],
            );
          }
        },
      ),
    );
    if (saved == true && mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = Localizations.localeOf(context).languageCode;
    if (_interfaceLanguage != current) {
      language = current;
      _interfaceLanguage = current;
    }
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final patient = AppStore.instance.role == 'patient';
    final diseases = AppStore.supportedDiseases;
    if (disease != 'Tout' && !diseases.contains(disease)) disease = 'Tout';
    final words = normalizeSearch(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    int score(Map<String, dynamic> f) => words
        .where(
          (w) => normalizeSearch(
            '${f['question']} ${f['answer']} ${(f['synonyms'] as List? ?? []).join(' ')}',
          ).contains(w),
        )
        .length;
    final rows =
        AppStore.instance
            .list('faq')
            .where(
              (f) =>
                  f['validated'] == true &&
                  f['language'] == language &&
                  (disease == 'Tout' || f['disease'] == disease) &&
                  (words.isEmpty || score(f) > 0),
            )
            .toList()
          ..sort((a, b) => score(b).compareTo(score(a)));
    final route = ModalRoute.of(context)?.settings.name ?? '/patient/faq';
    return MsPage(
      route: route,
      title: tx('FAQ médicale'),
      subtitle: tx('Informations générales validées'),
      navKind: route.startsWith('/moderator/')
          ? NavKind.moderator
          : NavKind.patient,
      navIndex: patient ? 4 : 2,
      children: [
        if (!patient) ...[
          MsInfoCard(
            title: tr('Gestion des FAQ', 'إدارة الأسئلة الشائعة'),
            subtitle: tr(
              'Toute modification doit être validée par le médecin avant publication.',
              'كل تعديل يحتاج مصادقة الطبيب قبل النشر.',
            ),
          ),
          TextButton.icon(
            onPressed: () =>
                Navigator.of(context).pushNamed('/moderator/queue'),
            icon: const Icon(Icons.add),
            label: Text(
              tr('Préparer depuis une demande', 'إعداد انطلاقاً من طلب'),
            ),
          ),
          for (final entry
              in AppStore.instance
                  .list('faqPrepared')
                  .where(
                    (e) =>
                        e['language'] == language &&
                        (disease == 'Tout' || e['disease'] == disease) &&
                        (words.isEmpty || score(e) > 0),
                  ))
            Card(
              child: ExpansionTile(
                title: Text(entry['question'] as String),
                subtitle: Text(
                  tr(
                    'En attente de validation du médecin',
                    'في انتظار مصادقة الطبيب',
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(entry['answer'] as String),
                  ),
                  TextButton.icon(
                    onPressed: () => edit(entry, pending: true),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(tr('Modifier la FAQ', 'تعديل السؤال الشائع')),
                  ),
                ],
              ),
            ),
        ],
        TextField(
          decoration: InputDecoration(
            labelText: tr(
              'Recherche par mots-clés',
              'البحث بالكلمات المفتاحية',
            ),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in ['Tout', ...diseases])
              ChoiceChip(
                label: Text(diseaseLabel(d)),
                selected: disease == d,
                onSelected: (_) => setState(() => disease = d),
              ),
          ],
        ),
        const SizedBox(height: 20),
        DropdownButton<String>(
          isExpanded: true,
          value: language,
          items: const [
            DropdownMenuItem(value: 'fr', child: Text('Français')),
            DropdownMenuItem(value: 'ar', child: Text('العربية')),
          ],
          onChanged: (v) => setState(() => language = v!),
        ),
        if (rows.isEmpty)
          Text(
            tr(
              'Aucun contenu validé ne correspond à votre recherche.',
              'لا يوجد محتوى مصادق عليه يطابق البحث.',
            ),
          ),
        for (final f in rows)
          Card(
            child: ExpansionTile(
              title: Text(f['question'] as String),
              trailing: !patient
                  ? IconButton(
                      onPressed: () => edit(f),
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: tr('Modifier la FAQ', 'تعديل السؤال الشائع'),
                    )
                  : null,
              subtitle: Text(
                '${diseaseLabel(f['disease'] as String)} • ${f['at']}',
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(f['answer'] as String),
                ),
                if (!patient)
                  TextButton.icon(
                    onPressed: () => edit(f),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(tr('Modifier la FAQ', 'تعديل السؤال الشائع')),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        MsInfoCard(
          title: tx('Information générale uniquement'),
          subtitle: tx('Pour une situation personnelle, posez une question.'),
        ),
        if (patient)
          TextButton.icon(
            onPressed: () => Navigator.of(context).pushNamed('/patient/ask'),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            label: Text(tr('Poser une question', 'طرح سؤال')),
          ),
      ],
    );
  }
}
