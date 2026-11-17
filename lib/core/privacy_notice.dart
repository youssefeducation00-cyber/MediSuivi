import 'package:flutter/material.dart';

import 'app_language.dart';

const privacyNoticeVersion = '09-08-2026-11-17-v2';
const privacyLawUrl =
    'https://www.cndp.ma/wp-content/uploads/2023/11/Loi-09-08-Fr.pdf';
const privacyRightsUrl =
    'https://www.cndp.ma/vos-droits-en-matiere-de-protection-des-donnees-a-caractere-personnel/';

Future<void> showPrivacyNotice(BuildContext context) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: Text(
      tr(
        'Vos données personnelles — Loi 09-08',
        'بياناتك الشخصية — القانون 09-08',
      ),
    ),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'La loi marocaine n° 09-08 du 18 février 2009 encadre le traitement des données personnelles. Résumé informatif ; le texte officiel fait référence.',
                'ينظم القانون المغربي 09-08 بتاريخ 18 فبراير 2009 معالجة البيانات الشخصية. هذا ملخص للإعلام ويُرجع إلى النص الرسمي.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Articles 1, 3 et 4 : données de santé sensibles ; objectifs précis, collecte limitée, conservation justifiée et consentement, sous les exceptions légales.',
                'المواد 1 و3 و4: بيانات الصحة حساسة؛ أغراض محددة وجمع محدود وحفظ مبرر وموافقة، مع الاستثناءات القانونية.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Article 5 : informer sur le responsable, les objectifs, les destinataires, les champs requis et les droits.',
                'المادة 5: الإعلام بالمسؤول والأغراض والمتلقين والحقول المطلوبة والحقوق.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Articles 7, 8 et 9 : accès, rectification et opposition dans les conditions légales ; recours auprès de la CNDP.',
                'المواد 7 و8 و9: الولوج والتصحيح والتعرض حسب الشروط القانونية، مع إمكانية اللجوء للجنة الوطنية.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Articles 23 à 26 : sécurité, confidentialité et secret professionnel. Les formalités CNDP restent nécessaires selon le traitement.',
                'المواد 23 إلى 26: الأمن والسرية والسر المهني. تبقى إجراءات اللجنة الوطنية لازمة حسب المعالجة.',
              ),
            ),
            const Divider(height: 24),
            Text(
              tr('Dans MediSuivi', 'داخل MediSuivi'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              tr(
                'Votre compte sert à vous identifier et à conserver votre dossier de suivi : profil, maladies, antécédents, allergies, traitements, mesures et documents que vous renseignez. Les champs marqués * sont nécessaires pour poursuivre l’étape concernée ; les autres sont facultatifs.',
                'يُستخدم حسابك للتعريف بك وحفظ ملف المتابعة: المعلومات الشخصية والأمراض والسوابق والحساسية والعلاجات والقياسات والوثائق التي تدخلها. الحقول بعلامة * لازمة لإتمام الخطوة والبقية اختيارية.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Le modérateur traite les demandes. Le spécialiste affecté ne reçoit que les éléments joints à votre question avec votre consentement. Le partage médical et l’assistance IA font l’objet de choix séparés. Cette case n’autorise ni une publicité ni un partage global de votre dossier.',
                'يتولى المشرف معالجة الطلبات. ولا يطلع الطبيب المعين إلا على العناصر المرفقة بسؤالك بموافقتك. مشاركة المعلومات الطبية والمساعدة بالذكاء الاصطناعي لهما اختيارات مستقلة. هذا الخيار لا يسمح بالإعلانات أو بمشاركة ملفك كاملاً.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Vous pouvez consulter et modifier les informations disponibles dans votre dossier et révoquer le partage d’une demande depuis son détail. Les autres demandes relatives à vos droits doivent être adressées au responsable du traitement.',
                'يمكنك الاطلاع على معلومات ملفك وتعديلها وسحب مشاركة طلب من تفاصيله. تُوجّه الطلبات الأخرى المتعلقة بحقوقك إلى المسؤول عن المعالجة.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr('Contact pour vos données', 'التواصل بشأن بياناتك'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SelectableText('Youssef.ISSAM@emines.um6p.ma'),
            const SizedBox(height: 12),
            Text(
              tr('Durée de conservation prévue', 'مدة الحفظ المقررة'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              tr(
                'Les données sont conservées pendant toute la durée d’utilisation de l’application, puis pendant quatre ans après la suppression du compte. Cette durée est la politique prévue de MediSuivi ; elle doit être justifiée au regard des finalités du traitement et des obligations applicables.',
                'تُحفظ البيانات طوال مدة استخدام التطبيق، ثم لمدة أربع سنوات بعد حذف الحساب. هذه هي سياسة الحفظ المقررة لـ MediSuivi، ويجب تبريرها وفق أغراض المعالجة والالتزامات المطبقة.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Notice de prototype : l’identité du responsable, les informations d’hébergement et la référence CNDP restent à compléter avant une utilisation avec des patients réels. Aucune autorisation CNDP n’est attestée par cette notice.',
                'إشعار نموذج أولي: يجب استكمال هوية المسؤول ومعلومات الاستضافة ومرجع اللجنة الوطنية قبل الاستخدام مع مرضى حقيقيين. هذا الإشعار لا يثبت وجود ترخيص من اللجنة.',
              ),
            ),
            const Divider(height: 24),
            Text(
              tr('Sources officielles CNDP', 'المصادر الرسمية للجنة الوطنية'),
            ),
            const SelectableText(privacyLawUrl),
            const SizedBox(height: 8),
            const SelectableText(privacyRightsUrl),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(ctx),
        child: Text(tr('Fermer', 'إغلاق')),
      ),
    ],
  ),
);
