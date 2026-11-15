import '../../core/widgets/ms_page.dart';
import '../../core/widgets/ms_components.dart';
import '../specs/screen_spec.dart';

import 'package:flutter/material.dart';

import '../../core/app_store.dart';
import '../../core/app_language.dart';
import '../../core/search_text.dart';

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
    final diseases = patient
        ? AppStore.instance.patientDiseases
        : AppStore.supportedDiseases;
    if (disease != 'Tout' && !diseases.contains(disease)) disease = 'Tout';
    final words = normalizeSearch(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    int score(Map<String, dynamic> f) => words
        .where(
          (w) => normalizeSearch('${f['question']} ${f['answer']}').contains(w),
        )
        .length;
    final rows =
        AppStore.instance
            .list('faq')
            .where(
              (f) =>
                  f['validated'] == true &&
                  (!patient || diseases.contains(f['disease'])) &&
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
      navIndex: 2,
      children: [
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
              subtitle: Text(
                '${diseaseLabel(f['disease'] as String)} • ${f['at']}',
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(f['answer'] as String),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        MsInfoCard(
          title: tx('Information générale uniquement'),
          subtitle: tx('Pour une situation personnelle, posez une question.'),
        ),
      ],
    );
  }
}
