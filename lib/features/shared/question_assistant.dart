import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';

import 'package:flutter/material.dart';

import '../../core/app_store.dart';
import '../../core/app_language.dart';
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
  bool aiConsent = false;
  bool busy = false;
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

  Future<void> submit() async {
    if (busy) return;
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
          onChanged: busy
              ? null
              : (v) => setState(() {
                  disease = v!;
                  selected.clear();
                }),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: input,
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
            onChanged: busy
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
        if (MedicalApi.connected && documents.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(tr('Documents utiles à joindre', 'الوثائق المفيدة للإرفاق')),
          for (var i = 0; i < documents.length; i++)
            CheckboxListTile(
              value: selectedDocuments.contains(i),
              onChanged: busy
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
            onChanged: busy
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
          onChanged: busy ? null : (v) => setState(() => consent = v!),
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
            value: aiConsent,
            onChanged: busy ? null : (v) => setState(() => aiConsent = v!),
            title: Text(
              tr(
                'Facultatif : j’autorise une proposition de traduction par le service IA OpenAI, si disponible.',
                'اختياري: أسمح باقتراح ترجمة عبر خدمة OpenAI للذكاء الاصطناعي إن توفرت.',
              ),
            ),
            subtitle: Text(
              tr(
                'Seul un texte anonymisé choisi par le médecin sera transmis. Refuser ne bloque pas sa réponse directe.',
                'لن يرسل إلا نص دون بيانات شخصية يختاره الطبيب. الرفض لا يمنع إجابته المباشرة.',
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
          onPressed: busy ? null : submit,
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
