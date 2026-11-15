import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/medical_api.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';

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
  List<Map<String, dynamic>> diseases = [], entries = [];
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
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final catalog = await api.catalog();
      final results = await api.auth.apiList(
        'faq',
        query: {
          'language': language,
          if (disease != 'all') 'disease': disease,
          if (search.text.trim().isNotEmpty) 'search': search.text.trim(),
        },
      );
      if (mounted && ticket == generation) {
        setState(() {
          diseases = catalog;
          entries = results;
        });
      }
    } catch (e) {
      if (mounted && ticket == generation) {
        setState(() {
          error = uiError(e);
          entries = [];
        });
      }
    } finally {
      if (mounted && ticket == generation) setState(() => loading = false);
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
    navIndex: 2,
    children: [
      TextField(
        controller: search,
        maxLength: 200,
        decoration: InputDecoration(
          labelText: tr('Mots-clés ou synonymes', 'كلمات مفتاحية أو مرادفات'),
          prefixIcon: const Icon(Icons.search),
        ),
        onSubmitted: (_) => load(),
        onChanged: (_) {
          debounce?.cancel();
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
      if (error != null) Semantics(liveRegion: true, child: Text(error!)),
      if (!loading && error == null && entries.isEmpty)
        MsEmptyState(
          icon: Icons.search_off_outlined,
          title: tr(
            'Aucun contenu validé trouvé',
            'لم يعثر على محتوى مصادق عليه',
          ),
          subtitle: tr(
            'Essayez un autre mot-clé, une autre maladie ou une autre langue.',
            'جرب كلمة مفتاحية أو مرضا أو لغة أخرى.',
          ),
        ),
      if (!loading)
        for (final entry in entries)
          Card(
            child: ExpansionTile(
              title: Text(entry['question'] as String),
              subtitle: Text(
                '${entry['language']} · ${tr('Publication', 'النشر')} : ${entry['published_at'].toString().split('T').first}',
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: SelectableText(entry['answer'] as String),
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
    ],
  );
}
