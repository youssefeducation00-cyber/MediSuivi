import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_store.dart';
import '../../core/app_language.dart';
import '../../core/care_plan.dart';
import '../../core/medical_workflow.dart';
import '../../core/measurement_format.dart';
import '../../core/medical_api.dart';

import 'dart:convert';

/// Guided question assistant (F05). Never displays an AI medical answer.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final input = TextEditingController();
  final selected = <int>{};
  final selectedDocuments = <int>{};
  String? submissionId, submissionSignature;
  String disease = 'Diabète';
  bool consent = false;
  bool sharePatientContext = false;
  bool specialtySharingConsent = false;
  bool useHealthContext = false;
  // No AI consent is inferred from the medical sharing checkbox.
  final bool aiConsent = false;
  bool busy = false;
  bool generating = false;
  bool get locked => busy || generating;
  bool get localAiSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  static const localAi = MethodChannel('medisuivi/local_ai');
  String? error;
  @override
  void initState() {
    super.initState();
    AppStore.instance.addListener(refresh);
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AppStore.instance.removeListener(refresh);
    input.dispose();
    super.dispose();
  }

  Future<void> generateDraft() async {
    if (locked || input.text.trim().isEmpty) return;
    final source = input.text.trim();
    if (source.length > 1200) {
      setState(
        () => error = tr(
          'Limitez votre texte à 1 200 caractères pour générer un brouillon avec le contexte.',
          'اختصر النص إلى ١٢٠٠ حرف لإنشاء مسودة تتضمن السياق.',
        ),
      );
      return;
    }
    final store = AppStore.instance;
    final plan = CarePlan(store);
    String excerpt(Object? value, int limit) => String.fromCharCodes(
      (value ?? '')
          .toString()
          .replaceAll(RegExp(r'[<>\x00]'), '')
          .runes
          .take(limit),
    );
    final measures = store.list('measures');
    final language = isArabic ? 'ar' : 'fr';
    final details = [
      'Pathologie : ${diseaseLabel(disease)}',
      if (useHealthContext) ...[
        for (final row in store.list('record:Allergies').take(4))
          'Allergie : ${excerpt(row['specific_allergen'] ?? row['allergen'] ?? row['name'], 80)}',
        for (final row
            in store
                .list('treatments')
                .where((row) => row['active'] != false)
                .take(4))
          'Traitement : ${excerpt(plan.title(row), 80)} ${excerpt(row['dosage'], 40)}',
      ],
      for (final index
          in selected.where((index) => index < measures.length).take(5))
        if ((measures[index]['disease'] ?? 'Diabète') == disease)
          'Mesure : ${excerpt(measures[index]['date'], 30)} · ${excerpt(measurementLabel(measures[index]), 100)}',
    ];
    final request =
        'Rédige uniquement un court brouillon à la première personne, prêt à être relu '
        'et envoyé à mon médecin. Garde le sens de mon message et termine par '
        'une question précise. Parmi les données ci-dessous, mentionne uniquement '
        'celles qui aident le médecin à comprendre ma question. N’invente aucune '
        'information et ne réponds pas à la question médicale. Langue : $language.\n\n'
        'Mon message : ${excerpt(source, 1200)}\n\n${details.join('\n')}';
    setState(() {
      generating = true;
      error = null;
    });
    try {
      final initialized =
          await localAi.invokeMethod<bool>('initialize') == true;
      if (!initialized) throw StateError('MedGemma indisponible');
      String draft;
      try {
        final result = await localAi.invokeMapMethod<String, dynamic>(
          'generate',
          {'message': request, 'responseLanguage': language},
        );
        draft = (result?['text'] as String? ?? '').trim();
        if (draft.isEmpty ||
            draft.length > 4000 ||
            result?['interrupted'] == true) {
          throw StateError('Brouillon incomplet');
        }
      } finally {
        await localAi.invokeMethod<void>('release');
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            tr('Brouillon proposé par MedGemma', 'مسودة مقترحة من MedGemma'),
          ),
          content: SingleChildScrollView(child: SelectableText(draft)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('Utiliser et modifier', 'استخدام وتعديل')),
            ),
          ],
        ),
      );
      if (mounted && accepted == true) input.text = draft;
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tr(
            'MedGemma n’a pas généré de brouillon. Vous pouvez réessayer ou rédiger votre question.',
            'تعذّر إنشاء مسودة. يمكنك المحاولة مجدداً أو كتابة سؤالك.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => generating = false);
    }
  }

  Future<void> submit() async {
    if (locked) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!AppStore.instance.patientDiseases.contains(disease)) {
        throw StateError('Maladie non sélectionnée');
      }
      final allMeasures = AppStore.instance.list('measures');
      final measures = [
        for (final index in selected)
          if (index < allMeasures.length &&
              (allMeasures[index]['disease'] ?? 'Diabète') == disease)
            allMeasures[index],
      ];
      if (MedicalApi.connected) {
        final signature = jsonEncode([
          input.text.trim(),
          disease,
          isArabic,
          consent,
          aiConsent,
          sharePatientContext,
          specialtySharingConsent,
          selected.toList()..sort(),
          selectedDocuments.toList()..sort(),
          AppStore.instance.data['dossierRevision'],
        ]);
        if (submissionSignature != signature) {
          submissionId = MedicalApi.requestId();
          submissionSignature = signature;
        }
        await MedicalApi().submit(
          id: submissionId!,
          text: input.text,
          disease: disease,
          language: isArabic ? 'ar' : 'fr',
          consent: consent,
          sharePatientContext: sharePatientContext,
          specialtySharingConsent: specialtySharingConsent,
          measurements: selected.toList()..sort(),
          documents: selectedDocuments.toList()..sort(),
          aiConsent: aiConsent,
        );
      } else {
        await MedicalWorkflow(AppStore.instance)
            .submit(input.text, disease, measures, consent);
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/patient/request-status');
    } catch (e) {
      if (mounted) {
        setState(
          () => error = MedicalApi.connected
              ? uiError(e)
              : tr(
                  'Renseignez votre question et acceptez le partage des éléments sélectionnés.',
                  'اكتب سؤالك ووافق على مشاركة المعلومات المحددة.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final diseases = AppStore.instance.patientDiseases;
    if (diseases.isEmpty) {
      return MsPage(
        route: '/patient/ask',
        title: tx('Poser une question'),
        navKind: NavKind.patient,
        navIndex: 2,
        children: [
          Text(
            tr(
              'Ajoutez une maladie à votre dossier pour préparer une question.',
              'أضف مرضاً إلى ملفك لإعداد سؤال.',
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () =>
                Navigator.of(context).pushNamed('/patient/diseases'),
            icon: const Icon(Icons.add),
            label: Text(tr('Ajouter une maladie', 'إضافة مرض')),
          ),
        ],
      );
    }
    if (!diseases.contains(disease)) disease = diseases.first;
    final measures = AppStore.instance
        .list('measures')
        .asMap()
        .entries
        .where((entry) => (entry.value['disease'] ?? 'Diabète') == disease)
        .toList();
    final documents = AppStore.instance.list('documents');
    final route = ModalRoute.of(context)?.settings.name ?? '/patient/chat';
    return MsPage(
      route: route,
      title: route == '/patient/ask'
          ? tx('Poser une question')
          : tr('Assistant de questions', 'مساعد الأسئلة'),
      subtitle: tx('Message médical non urgent'),
      navKind: NavKind.patient,
      navIndex: 2,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              tr(
                'Je vous aide à préparer une question pour votre spécialiste. Seule une réponse validée par un médecin sera visible. Ce service ne prend pas en charge les urgences.',
                'أساعدك على إعداد سؤال للطبيب المختص. لا تظهر الإجابة الطبية إلا بعد مصادقة الطبيب. هذه الخدمة ليست للطوارئ.',
              ),
            ),
          ),
        ),
        if (!MedicalApi.connected)
          Text(
            tr(
              'Démonstration locale : aucune transmission à un professionnel réel.',
              'عرض محلي: لا يتم إرسال المعلومات إلى طبيب حقيقي.',
            ),
          ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          isExpanded: true,
          itemHeight: null,
          initialValue: disease,
          decoration: InputDecoration(labelText: tr('Pathologie *', 'المرض *')),
          items: [
            for (final d in diseases)
              DropdownMenuItem(value: d, child: Text(diseaseLabel(d))),
          ],
          onChanged: locked
              ? null
              : (v) => setState(() {
                  disease = v!;
                  selected.clear();
                }),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: input,
          enabled: !locked,
          onChanged: (_) => setState(() {}),
          minLines: 4,
          maxLines: 8,
          maxLength: 4000,
          decoration: InputDecoration(
            labelText: tr('Votre question *', 'سؤالك *'),
            hintText: tr(
              'Décrivez votre question et le contexte utile.',
              'اكتب سؤالك والمعلومات المفيدة.',
            ),
          ),
        ),
        Text(
          tr(
            'Choisissez les mesures utiles à joindre',
            'اختر القياسات المفيدة لإرفاقها',
          ),
        ),
        if (measures.isEmpty)
          Text(
            tr(
              'Aucune mesure pour cette pathologie.',
              'لا توجد قياسات لهذا المرض.',
            ),
          ),
        for (final m in measures)
          CheckboxListTile(
            value: selected.contains(m.key),
            onChanged: locked
                ? null
                : (v) => setState(() {
                    if (v == true) {
                      selected.add(m.key);
                    } else {
                      selected.remove(m.key);
                    }
                  }),
            title: Text(measurementLabel(m.value)),
            subtitle: Text(m.value['date']?.toString() ?? ''),
          ),
        if (localAiSupported) ...[
          CheckboxListTile(
            value: useHealthContext,
            onChanged: locked
                ? null
                : (value) => setState(() => useHealthContext = value == true),
            title: Text(
              tr(
                'Utiliser mes traitements et allergies dans le brouillon IA',
                'استخدام علاجاتي وحساسياتي في مسودة الذكاء الاصطناعي',
              ),
            ),
          ),
          OutlinedButton.icon(
            onPressed: locked || input.text.trim().isEmpty
                ? null
                : generateDraft,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: Text(
              generating
                  ? tr('Rédaction en cours…', 'جارٍ إعداد المسودة…')
                  : tr(
                      'Proposer un brouillon avec MedGemma',
                      'اقتراح مسودة باستخدام MedGemma',
                    ),
            ),
          ),
          Text(
            tr(
              'Sur cet appareil, MedGemma utilise votre texte, la pathologie et les mesures cochées. Vérifiez les informations avant l’envoi.',
              'يستخدم MedGemma على هذا الجهاز نصك والمرض والقياسات المحددة. راجع المعلومات قبل الإرسال.',
            ),
          ),
        ],
        if (MedicalApi.connected && documents.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(tr('Documents utiles à joindre', 'الوثائق المفيدة للإرفاق')),
          for (var i = 0; i < documents.length; i++)
            CheckboxListTile(
              value: selectedDocuments.contains(i),
              onChanged: locked
                  ? null
                  : (value) => setState(() {
                      if (value == true) {
                        selectedDocuments.add(i);
                      } else {
                        selectedDocuments.remove(i);
                      }
                    }),
              title: Text(
                documents[i]['text']?.toString() ?? tr('Document', 'وثيقة'),
              ),
            ),
        ],
        if (MedicalApi.connected)
          CheckboxListTile(
            value: sharePatientContext,
            onChanged: locked
                ? null
                : (v) => setState(() => sharePatientContext = v == true),
            title: Text(
              tr('Joindre mon contexte patient', 'إرفاق معلوماتي الصحية'),
            ),
            subtitle: Text(
              tr(
                'Âge, sexe, antécédents, allergies et traitements seront copiés avec cette question et accessibles au médecin affecté.',
                'سيتم إرفاق العمر والجنس والسوابق والحساسية والعلاجات بهذا السؤال للطبيب المعين.',
              ),
            ),
          ),
        CheckboxListTile(
          value: consent,
          onChanged: locked ? null : (v) => setState(() => consent = v!),
          title: Text(
            tr(
              MedicalApi.connected
                  ? 'J’autorise le spécialiste affecté à consulter cette question et uniquement les mesures et documents sélectionnés.'
                  : 'J’autorise le spécialiste affecté à consulter cette question et uniquement les mesures sélectionnées.',
              MedicalApi.connected
                  ? 'أسمح للطبيب المختص المعيّن بالاطلاع على هذا السؤال والقياسات والوثائق المحددة فقط.'
                  : 'أسمح للطبيب المختص المعيّن بالاطلاع على هذا السؤال والقياسات المحددة فقط.',
            ),
          ),
        ),
        if (MedicalApi.connected)
          CheckboxListTile(
            value: specialtySharingConsent,
            onChanged: locked
                ? null
                : (value) =>
                      setState(() => specialtySharingConsent = value == true),
            title: Text(
              tr(
                'J’autorise aussi les médecins disponibles de la spécialité à lire le texte de ma question jusqu’à sa prise en charge.',
                'أسمح أيضاً للأطباء المتاحين في التخصص بقراءة نص سؤالي إلى أن يتولى أحدهم الطلب.',
              ),
            ),
            subtitle: Text(
              tr(
                'Les pièces jointes et le contexte patient sont accessibles au médecin qui prend en charge la question.',
                'يمكن للطبيب الذي يتولى الطلب الاطلاع على المرفقات ومعلومات المريض.',
              ),
            ),
          ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: locked ? null : submit,
          child: Text(
            MedicalApi.connected
                ? tr('Envoyer la question', 'إرسال السؤال')
                : tr(
                    'Soumettre la question (démo)',
                    'إرسال السؤال (عرض تجريبي)',
                  ),
          ),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context).pushNamed('/patient/request-status'),
          child: Text(tr('Suivre mes demandes', 'تتبع طلباتي')),
        ),
      ],
    );
  }
}
