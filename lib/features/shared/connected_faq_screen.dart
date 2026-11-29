import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/medical_api.dart';
import '../../core/search_text.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';
import 'faq_edit_dialog.dart';
import 'reference_library_screen.dart';

class ConnectedFaqScreen extends StatefulWidget {
  const ConnectedFaqScreen({super.key, required this.route});
  final String route;
  @override
  State<ConnectedFaqScreen> createState() => _ConnectedFaqScreenState();
}

class _ConnectedFaqScreenState extends State<ConnectedFaqScreen> {
  final api = MedicalApi();
  final search = TextEditingController();
  Timer? debounce;
  List<Map<String, dynamic>> diseases = [], entries = [], proposals = [];
  bool get moderator => widget.route.startsWith('/moderator/');
  String language = 'fr', disease = 'all';
  String? interfaceLanguage, error;
  bool loading = true;
  int generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).languageCode;
    if (interfaceLanguage != locale) {
      interfaceLanguage = locale;
      language = locale;
      load();
    }
  }

  Future<void> load() async {
    debounce?.cancel();
    final ticket = ++generation;
    final contentLanguage = language;
    final diseaseFilter = disease;
    final keyword = search.text.trim();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final catalog = await api.catalog();
      if (!mounted || ticket != generation) return;
      final results = await api.auth.apiList(
        'faq',
        query: {
          'language': contentLanguage,
          if (diseaseFilter != 'all') 'disease': diseaseFilter,
          if (keyword.isNotEmpty) 'search': keyword,
        },
      );
      if (!mounted || ticket != generation) return;
      final drafts = moderator
          ? await api.proposals()
          : <Map<String, dynamic>>[];
      if (mounted && ticket == generation) {
        setState(() {
          diseases = catalog;
          entries = results;
          proposals = drafts
              .where(
                (entry) =>
                    entry['language'] == contentLanguage &&
                    (diseaseFilter == 'all' ||
                        catalog.any(
                          (d) =>
                              d['code'] == diseaseFilter &&
                              d['id'] == entry['disease'],
                        )) &&
                    matchesSearch(
                      '${entry['question']} ${entry['answer']} ${(entry['synonyms'] as List? ?? []).join(' ')}',
                      keyword,
                    ),
              )
              .toList();
        });
      }
    } catch (e) {
      if (mounted && ticket == generation) {
        setState(() {
          error = uiError(e);
          entries = [];
          proposals = [];
        });
      }
    } finally {
      if (mounted && ticket == generation) setState(() => loading = false);
    }
  }

  Future<void> edit(Map<String, dynamic> entry) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FaqEditDialog(
        entry: entry,
        onSave: (values) async {
          await api.auth.api(
            'faq-proposals/${entry['id']}/revise',
            body: {...values, 'revision': entry['revision']},
          );
        },
      ),
    );
    if (saved == true && mounted) {
      await load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Modification transmise au médecin pour validation.',
                'أُرسل التعديل إلى الطبيب للمصادقة.',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    generation++;
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MsPage(
    route: widget.route,
    title: tx('FAQ médicale'),
    subtitle: tr(
      'Contenus généraux validés par un médecin',
      'محتويات عامة صادق عليها طبيب',
    ),
    navKind: widget.route.startsWith('/moderator/')
        ? NavKind.moderator
        : NavKind.patient,
    navIndex: moderator ? 2 : 4,
    children: [
      if (moderator) ...[
        MsInfoCard(
          title: tr('Gestion des FAQ', 'إدارة الأسئلة الشائعة'),
          subtitle: tr(
            'Modifiez une FAQ ou préparez-en une depuis une demande répondue. Le médecin valide chaque publication.',
            'عدّل سؤالاً شائعاً أو أعدّه انطلاقاً من طلب تمت الإجابة عنه. يصادق الطبيب على كل نشر.',
          ),
        ),
        TextButton.icon(
          onPressed: () => Navigator.of(context).pushNamed('/moderator/queue'),
          icon: const Icon(Icons.add),
          label: Text(
            tr('Préparer depuis une demande', 'إعداد انطلاقاً من طلب'),
          ),
        ),
        const SizedBox(height: 16),
        MsInfoCard(
          title: tr('Références importées', 'المراجع المستوردة'),
          subtitle: tr(
            'Consultez les fiches, leurs traductions et leurs sources.',
            'اطّلع على البطاقات وترجماتها ومصادرها.',
          ),
        ),
        TextButton.icon(
          icon: const Icon(Icons.library_books_outlined),
          label: Text(
            tr('Ouvrir les références importées', 'فتح المراجع المستوردة'),
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ReferenceLibraryScreen(),
            ),
          ),
        ),
      ],
      if (!moderator)
        OutlinedButton.icon(
          icon: const Icon(Icons.library_books_outlined),
          label: Text(
            tr('Consulter les fiches MedQuAD', 'اطّلع على بطاقات MedQuAD'),
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ReferenceLibraryScreen(initialLanguage: language),
            ),
          ),
        ),
      TextField(
        controller: search,
        maxLength: 200,
        decoration: InputDecoration(
          labelText: tr('Mots-clés ou synonymes', 'كلمات مفتاحية أو مرادفات'),
          prefixIcon: const Icon(Icons.search),
          suffixIcon: search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: tr('Effacer la recherche', 'مسح البحث'),
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    search.clear();
                    load();
                  },
                ),
        ),
        onSubmitted: (_) => load(),
        onChanged: (_) {
          debounce?.cancel();
          generation++;
          setState(() {
            loading = true;
            error = null;
          });
          debounce = Timer(const Duration(milliseconds: 350), load);
        },
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(tx('Tout')),
            selected: disease == 'all',
            onSelected: (_) {
              disease = 'all';
              load();
            },
          ),
          for (final d in diseases)
            ChoiceChip(
              label: Text(diseaseLabel(d['name_fr'] as String)),
              selected: disease == d['code'],
              onSelected: (_) {
                disease = d['code'] as String;
                load();
              },
            ),
        ],
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: ValueKey(language),
        initialValue: language,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr('Langue du contenu', 'لغة المحتوى'),
        ),
        items: const [
          DropdownMenuItem(value: 'fr', child: Text('Français')),
          DropdownMenuItem(value: 'ar', child: Text('العربية')),
        ],
        onChanged: (v) {
          language = v!;
          load();
        },
      ),
      const SizedBox(height: 16),
      if (loading) const LinearProgressIndicator(),
      if (error != null) ...[
        Semantics(liveRegion: true, child: Text(error!)),
        TextButton.icon(
          onPressed: load,
          icon: const Icon(Icons.refresh),
          label: Text(tr('Réessayer', 'إعادة المحاولة')),
        ),
      ],
      if (!loading && error == null && entries.isEmpty && proposals.isEmpty)
        MsEmptyState(
          icon: Icons.search_off_outlined,
          title: tr(
            'Aucun contenu validé trouvé',
            'لم يعثر على محتوى مصادق عليه',
          ),
          subtitle: search.text.trim().isEmpty && disease == 'all'
              ? moderator
                    ? tr(
                        'Aucune FAQ ni proposition dans cette langue pour le moment.',
                        'لا توجد أسئلة شائعة أو مقترحات بهذه اللغة حالياً.',
                      )
                    : tr(
                        'Aucune FAQ publiée dans cette langue pour le moment. Vous pouvez poser votre question à un médecin.',
                        'لا توجد أسئلة شائعة منشورة بهذه اللغة حالياً. يمكنك طرح سؤالك على طبيب.',
                      )
              : tr(
                  'Essayez un autre mot-clé, une autre maladie ou une autre langue.',
                  'جرب كلمة مفتاحية أو مرضا أو لغة أخرى.',
                ),
        ),
      if (!loading)
        for (final entry in proposals)
          Card(
            child: ExpansionTile(
              title: Text(entry['question'] as String),
              trailing: IconButton(
                onPressed: () => edit(entry),
                icon: const Icon(Icons.edit_outlined),
                tooltip: tr('Modifier la FAQ', 'تعديل السؤال الشائع'),
              ),
              subtitle: Text(
                tr(
                  'En attente de validation du médecin',
                  'في انتظار مصادقة الطبيب',
                ),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: SelectableText(entry['answer'] as String),
                ),
                TextButton.icon(
                  onPressed: () => edit(entry),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tr('Modifier la FAQ', 'تعديل السؤال الشائع')),
                ),
              ],
            ),
          ),
      if (!loading)
        for (final entry in entries)
          Card(
            child: ExpansionTile(
              title: Text(entry['question'] as String),
              trailing: moderator
                  ? IconButton(
                      onPressed: () => edit(entry),
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: tr('Modifier la FAQ', 'تعديل السؤال الشائع'),
                    )
                  : null,
              subtitle: Text(
                '${entry['language']} · ${tr('Publication', 'النشر')} : ${entry['published_at'].toString().split('T').first}',
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: SelectableText(entry['answer'] as String),
                ),
                if (moderator)
                  TextButton.icon(
                    onPressed: () => edit(entry),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(tr('Modifier la FAQ', 'تعديل السؤال الشائع')),
                  ),
              ],
            ),
          ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: loading ? null : load,
        icon: const Icon(Icons.refresh),
        label: Text(tr('Actualiser', 'تحديث')),
      ),
      MsInfoCard(
        title: tx('Information générale uniquement'),
        subtitle: tx('Pour une situation personnelle, posez une question.'),
      ),
      if (!moderator)
        TextButton.icon(
          onPressed: () => Navigator.of(context).pushNamed('/patient/ask'),
          icon: const Icon(Icons.chat_bubble_outline_rounded),
          label: Text(tr('Poser une question', 'طرح سؤال')),
        ),
    ],
  );
}
