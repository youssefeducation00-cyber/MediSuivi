import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/ms_page.dart';
import '../../core/widgets/ms_components.dart';
import '../specs/screen_spec.dart';

class DiseaseSelectionScreen extends StatefulWidget {
  const DiseaseSelectionScreen({super.key, this.onboarding = false});
  final bool onboarding;
  @override
  State<DiseaseSelectionScreen> createState() => _DiseaseSelectionScreenState();
}

class _DiseaseSelectionScreenState extends State<DiseaseSelectionScreen> {
  final store = AppStore.instance;
  late final existing = store.patientDiseases.toSet();
  late final selected = {...existing};
  late bool noKnownDiseases =
      store.data['noKnownDiseases'] == true && existing.isEmpty;
  bool busy = false;
  String? error;

  Future<void> save() async {
    if (busy) return;
    if (selected.isEmpty && !noKnownDiseases) {
      setState(
        () => error = tr(
          'Choisissez une maladie ou cochez « Aucune des maladies proposées ».',
          'اختر مرضاً أو حدد عدم وجود أي من الأمراض المقترحة.',
        ),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await store.savePatientDiseases(
        selected,
        noKnownDiseases: noKnownDiseases,
      );
      if (widget.onboarding) {
        await store.set('onboardingRoute', '/general-info');
      }
      if (!mounted) return;
      if (widget.onboarding) {
        Navigator.of(context).pushNamed('/general-info');
      } else {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tr(
            'Enregistrement impossible. Réessayez.',
            'تعذر الحفظ. أعد المحاولة.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => MsPage(
    route: widget.onboarding ? '/diseases' : '/patient/diseases',
    title: widget.onboarding
        ? tr('Mes maladies', 'أمراضي')
        : tr('Ajouter une maladie', 'إضافة مرض'),
    subtitle: tr(
      'Votre espace s’adapte uniquement aux maladies que vous choisissez.',
      'تتكيف مساحتك مع الأمراض التي تختارها فقط.',
    ),
    navKind: widget.onboarding ? NavKind.none : NavKind.patient,
    navIndex: 1,
    children: [
      MsInfoCard(
        icon: Icons.tune_rounded,
        title: tr('Un suivi qui vous ressemble', 'متابعة تناسبك'),
        subtitle: tr(
          'Sélectionnez une ou plusieurs maladies déjà diagnostiquées. Vous pourrez ajouter un autre suivi plus tard, sans recommencer votre dossier.',
          'اختر مرضاً أو أكثر تم تشخيصها. يمكنك إضافة متابعة أخرى لاحقاً دون إعادة إنشاء ملفك.',
        ),
      ),
      const SizedBox(height: 24),
      for (final disease in AppStore.supportedDiseases) ...[
        Builder(
          builder: (context) {
            final chosen = selected.contains(disease);
            final locked = !widget.onboarding && existing.contains(disease);
            return Semantics(
              selected: chosen,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: chosen ? AppColors.primarySoft : Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: chosen ? AppColors.primary : AppColors.border,
                    width: chosen ? 1.5 : 1,
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    key: ValueKey('disease:$disease'),
                    value: chosen,
                    onChanged: busy || locked
                        ? null
                        : (value) => setState(() {
                            value == true
                                ? selected.add(disease)
                                : selected.remove(disease);
                            if (selected.isNotEmpty) noKnownDiseases = false;
                            error = null;
                          }),
                    secondary: Icon(
                      disease == 'Diabète'
                          ? Icons.water_drop_outlined
                          : disease == 'Hypertension'
                          ? Icons.favorite_border_rounded
                          : Icons.air_rounded,
                      color: chosen
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    title: Text(
                      diseaseLabel(disease),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      locked
                          ? tr('Déjà dans votre dossier', 'موجود في ملفك')
                          : disease == 'Diabète'
                          ? tr(
                              'Glycémie et suivi prescrit',
                              'سكر الدم والمتابعة الموصوفة',
                            )
                          : disease == 'Hypertension'
                          ? tr(
                              'Tension et fréquence cardiaque',
                              'ضغط الدم ومعدل ضربات القلب',
                            )
                          : tr(
                              'Symptômes et suivi respiratoire',
                              'الأعراض والمتابعة التنفسية',
                            ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    controlAffinity: ListTileControlAffinity.trailing,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
      ],
      if (widget.onboarding || existing.isEmpty)
        CheckboxListTile(
          key: const ValueKey('no-known-diseases'),
          value: noKnownDiseases,
          title: Text(
            tr(
              'Aucune des maladies proposées',
              'لا يوجد أي من الأمراض المقترحة',
            ),
          ),
          subtitle: Text(
            tr(
              'Je ne suis pas diagnostiqué pour ces maladies. Les autres maladies pourront être renseignées dans les antécédents.',
              'لم يتم تشخيصي بهذه الأمراض. يمكن تسجيل الأمراض الأخرى في السوابق المرضية.',
            ),
          ),
          onChanged: busy
              ? null
              : (value) => setState(() {
                  noKnownDiseases = value == true;
                  if (noKnownDiseases) selected.clear();
                  error = null;
                }),
        ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(error!, style: const TextStyle(color: AppColors.danger)),
        ),
      const SizedBox(height: 12),
      ElevatedButton.icon(
        onPressed: busy ? null : save,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check_rounded),
        label: Text(
          widget.onboarding
              ? tr('Continuer', 'متابعة')
              : tr('Enregistrer mes suivis', 'حفظ متابعاتي'),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        tr(
          'Vos mesures et vos informations existantes sont conservées.',
          'تبقى قياساتك ومعلوماتك الحالية محفوظة.',
        ),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}
