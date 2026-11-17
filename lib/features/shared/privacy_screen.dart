import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/auth_service.dart';
import '../../core/medical_api.dart';
import '../../core/privacy_notice.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  final store = AppStore.instance;
  Map<String, dynamic>? data;
  bool loading = true, busy = false, accepted = false;
  String? error, success;
  bool get connected => MedicalApi.connected;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = connected
          ? await AuthService.instance.api('auth/privacy')
          : null;
      if (mounted) setState(() => data = result);
    } catch (e) {
      if (mounted) {
        setState(() {
          data = null;
          error = uiError(e);
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = success = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = uiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export() async {
    await store.flush();
    final content = connected
        ? await AuthService.instance.api('auth/data-export')
        : {'format': 'medisuivi-local-export-v1', 'dossier': store.data};
    final path = await FilePicker.saveFile(
      dialogTitle: tr('Exporter mes données', 'تصدير بياناتي'),
      fileName:
          'medisuivi-donnees-${DateTime.now().toIso8601String().substring(0, 10)}.json',
      bytes: Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(content)),
      ),
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (mounted && path != null) {
      setState(
        () => success = tr(
          'Export enregistré. Ce fichier contient vos données personnelles : conservez-le dans un endroit sûr.',
          'تم حفظ التصدير. يحتوي الملف على بيانات شخصية، احتفظ به في مكان آمن.',
        ),
      );
    }
  }

  Future<void> credentials(bool deleting) async {
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _CredentialsDialog(deleting: deleting),
    );
    if (values == null || !mounted) return;
    final navigator = Navigator.of(context);
    await run(() async {
      await store.flush();
      if (deleting) {
        await AuthService.instance.api('auth/delete-account', body: values);
        final cleanup = store.forgetCurrentAccount();
        navigator.pushNamedAndRemoveUntil('/role', (_) => false);
        await cleanup;
      } else {
        await AuthService.instance.api('auth/change-password', body: values);
        final cleanup = store.signOut();
        navigator.pushNamedAndRemoveUntil('/patient-login', (_) => false);
        await cleanup;
      }
    });
  }

  Widget action(
    String text,
    IconData icon,
    VoidCallback callback, {
    bool danger = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: OutlinedButton.icon(
      onPressed: busy || loading ? null : callback,
      style: danger
          ? OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            )
          : null,
      icon: Icon(icon),
      label: Text(text),
    ),
  );
  String date(dynamic raw) {
    final date = DateTime.tryParse('$raw')?.toLocal();
    return date == null
        ? '—'
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final account = data?['account'] as Map? ?? {};
    final current =
        data != null &&
        account['privacy_notice_version'] == data!['current_notice_version'] &&
        account['privacy_notice_accepted_at'] != null;
    return MsPage(
      route: '/patient/privacy',
      title: tr('Mes données et ma sécurité', 'بياناتي وأمان حسابي'),
      subtitle: tr(
        'Vos informations, vos choix et les actions disponibles sur votre compte.',
        'معلوماتك واختياراتك والإجراءات المتاحة لحسابك.',
      ),
      navKind: NavKind.patient,
      navIndex: 3,
      children: [
        if (loading) const Center(child: CircularProgressIndicator()),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (success != null) Text(success!),
        TextButton.icon(
          onPressed: busy ? null : load,
          icon: const Icon(Icons.refresh),
          label: Text(tr('Actualiser', 'تحديث')),
        ),
        if (!connected)
          MsInfoCard(
            title: tr('Données locales', 'بيانات محلية'),
            subtitle: tr(
              'Les actions de sécurité du compte nécessitent une connexion à un compte réel. Vous pouvez consulter la notice et exporter vos données locales.',
              'تتطلب إجراءات أمان الحساب اتصالاً بحساب فعلي. يمكنك قراءة الإشعار وتصدير بياناتك المحلية.',
            ),
          ),
        TextButton.icon(
          onPressed: () => showPrivacyNotice(context),
          icon: const Icon(Icons.privacy_tip_outlined),
          label: Text(tr('En connaître plus', 'معرفة المزيد')),
        ),
        if (data != null) ...[
          MsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${tr('Compte', 'الحساب')} : ${account['email'] ?? ''}'),
                Text(
                  '${tr('Notice acceptée le', 'تاريخ قبول الإشعار')} : ${date(account['privacy_notice_accepted_at'])}',
                ),
                Text(
                  '${tr('Version acceptée', 'النسخة المقبولة')} : ${account['privacy_notice_version'] ?? '—'}',
                ),
                Text(
                  '${tr('Demandes actuellement partagées', 'الطلبات المشاركة حالياً')} : ${data!['shared_questions']}',
                ),
              ],
            ),
          ),
          if (!current) ...[
            CheckboxListTile(
              key: const ValueKey('renew-privacy-acceptance'),
              value: accepted,
              onChanged: busy
                  ? null
                  : (v) => setState(() => accepted = v == true),
              title: Text(
                tr(
                  'J’ai lu la notice actuelle et j’accepte le traitement pour mon compte et mon dossier de suivi.',
                  'قرأت الإشعار الحالي وأوافق على المعالجة لحسابي وملف متابعتي.',
                ),
              ),
            ),
            OutlinedButton(
              onPressed: busy || !accepted
                  ? null
                  : () => run(() async {
                      await AuthService.instance.api(
                        'auth/privacy',
                        body: {
                          'accepted': true,
                          'version': privacyNoticeVersion,
                        },
                      );
                      await load();
                    }),
              child: Text(tr('Enregistrer mon accord', 'حفظ موافقتي')),
            ),
          ],
          action(
            tr(
              'Consulter mes demandes et leurs partages',
              'عرض طلباتي ومشاركتها',
            ),
            Icons.question_answer_outlined,
            () => Navigator.of(context).pushNamed('/patient/request-status'),
          ),
          if ((data!['shared_questions'] as num? ?? 0) > 0)
            action(
              tr('Révoquer tous mes partages', 'سحب جميع مشاركاتي'),
              Icons.link_off,
              () => run(() async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(
                      tr('Révoquer les partages ?', 'سحب المشاركات؟'),
                    ),
                    content: Text(
                      tr(
                        'Les spécialistes perdront l’accès aux demandes et pièces partagées. Les FAQ déjà publiées et anonymisées resteront publiques.',
                        'سيفقد المختصون الوصول إلى الطلبات والمرفقات المشاركة. تبقى الأسئلة الشائعة المنشورة والمجهولة الهوية عامة.',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(tx('Annuler')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(tr('Révoquer', 'سحب')),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await AuthService.instance.api(
                    'auth/revoke-sharing',
                    body: {},
                  );
                  await load();
                }
              }),
            ),
        ],
        if (!connected || data != null) ...[
          action(
            tr('Exporter mes données', 'تصدير بياناتي'),
            Icons.download_outlined,
            () => run(export),
          ),
          const SizedBox(height: 20),
          MsInfoCard(
            title: tr('Contact et conservation', 'التواصل والحفظ'),
            subtitle: tr(
              'Contact : Youssef.ISSAM@emines.um6p.ma. Conservation pendant l’utilisation puis quatre ans après la fermeture du compte. La purge des comptes arrivés à échéance doit être exécutée régulièrement par l’exploitant.',
              'التواصل: Youssef.ISSAM@emines.um6p.ma. تُحفظ البيانات طوال الاستخدام ثم أربع سنوات بعد إغلاق الحساب. يجب على المشغل تنفيذ حذف البيانات التي انتهت مدة حفظها بانتظام.',
            ),
          ),
        ],
        if (data != null) ...[
          action(
            tr('Changer mon mot de passe', 'تغيير كلمة المرور'),
            Icons.password,
            () => credentials(false),
          ),
          action(
            tr('Supprimer mon compte', 'حذف حسابي'),
            Icons.delete_forever_outlined,
            () => credentials(true),
            danger: true,
          ),
        ],
      ],
    );
  }
}

class _CredentialsDialog extends StatefulWidget {
  const _CredentialsDialog({required this.deleting});
  final bool deleting;
  @override
  State<_CredentialsDialog> createState() => _CredentialsDialogState();
}

class _CredentialsDialogState extends State<_CredentialsDialog> {
  final form = GlobalKey<FormState>();
  final password = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  @override
  void dispose() {
    password.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.deleting
          ? tr('Supprimer mon compte', 'حذف حسابي')
          : tr('Changer mon mot de passe', 'تغيير كلمة المرور'),
    ),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.deleting
                    ? tr(
                        'Votre accès sera fermé immédiatement, tous les partages seront révoqués et le cache local sera effacé. Les données seront archivées quatre ans avant leur purge. Saisissez SUPPRIMER pour confirmer.',
                        'سيُغلق الوصول فوراً وتُسحب المشاركات وتُحذف النسخة المحلية. ستؤرشف البيانات أربع سنوات قبل حذفها. اكتب SUPPRIMER للتأكيد.',
                      )
                    : tr(
                        'Après modification, vous devrez vous reconnecter sur tous vos appareils.',
                        'بعد التغيير يجب إعادة تسجيل الدخول على جميع أجهزتك.',
                      ),
              ),
              TextFormField(
                controller: password,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: tr(
                    'Mot de passe actuel *',
                    'كلمة المرور الحالية *',
                  ),
                ),
                validator: (v) => (v ?? '').isEmpty
                    ? tr('Champ obligatoire', 'حقل إلزامي')
                    : null,
              ),
              if (!widget.deleting)
                TextFormField(
                  controller: next,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: tr(
                      'Nouveau mot de passe *',
                      'كلمة المرور الجديدة *',
                    ),
                  ),
                  validator: (v) => (v ?? '').isEmpty
                      ? tr('Champ obligatoire', 'حقل إلزامي')
                      : null,
                ),
              TextFormField(
                controller: confirm,
                obscureText: !widget.deleting,
                decoration: InputDecoration(
                  labelText: widget.deleting
                      ? 'SUPPRIMER *'
                      : tr(
                          'Confirmer le nouveau mot de passe *',
                          'تأكيد كلمة المرور الجديدة *',
                        ),
                ),
                validator: (v) => widget.deleting
                    ? (v == 'SUPPRIMER'
                          ? null
                          : tr('Saisissez SUPPRIMER', 'اكتب SUPPRIMER'))
                    : (v == next.text && next.text.isNotEmpty
                          ? null
                          : tr(
                              'Les mots de passe ne correspondent pas.',
                              'كلمتا المرور غير متطابقتين.',
                            )),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tx('Annuler')),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(
              context,
              widget.deleting
                  ? {'password': password.text, 'confirmation': confirm.text}
                  : {
                      'current_password': password.text,
                      'new_password': next.text,
                    },
            );
          }
        },
        child: Text(
          widget.deleting
              ? tr('Supprimer mon compte', 'حذف حسابي')
              : tr('Modifier le mot de passe', 'تغيير كلمة المرور'),
        ),
      ),
    ],
  );
}
