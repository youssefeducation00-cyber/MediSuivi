import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/auth_service.dart';

Future<void> showPhotoOcrDialog(BuildContext context, Uint8List image) =>
    showDialog<void>(
      context: context,
      builder: (_) => _PhotoOcrDialog(image: image),
    );

class _PhotoOcrDialog extends StatefulWidget {
  const _PhotoOcrDialog({required this.image});

  final Uint8List image;

  @override
  State<_PhotoOcrDialog> createState() => _PhotoOcrDialogState();
}

class _PhotoOcrDialogState extends State<_PhotoOcrDialog> {
  late String language = isArabic ? 'ar' : 'fr';
  bool consent = false;
  bool loading = false;
  String? error;
  String? extraction;
  String? translation;

  Future<void> analyze() async {
    if (!consent || loading) return;
    if (widget.image.length > 10 * 1024 * 1024) {
      setState(
        () => error = tr(
          'Photo limitée à 10 Mo.',
          'الحد الأقصى للصورة 10 ميغابايت.',
        ),
      );
      return;
    }
    setState(() {
      loading = true;
      error = extraction = translation = null;
    });
    try {
      final result = await AuthService.instance.api(
        'photo-ocr',
        body: {
          'image_base64': base64Encode(widget.image),
          'language': language,
          'consent': consent,
        },
        timeout: const Duration(seconds: 55),
      );
      if (!mounted) return;
      setState(() {
        extraction = result['extraction'] as String;
        translation = result['translation'] as String;
      });
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        error = failure is AuthFailure && failure.status == 503
            ? tr(
                'Lecture par Gemini indisponible. Réessayez plus tard.',
                'القراءة عبر Gemini غير متاحة. حاول لاحقاً.',
              )
            : uiError(failure);
      });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Lire et traduire la photo', 'قراءة الصورة وترجمتها')),
    scrollable: true,
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'Gemini peut lire la photo sélectionnée et proposer une traduction. Vous pouvez fermer cette fenêtre pour conserver la photo sans analyse.',
              'يمكن لـ Gemini قراءة الصورة المحددة واقتراح ترجمة. يمكنك إغلاق هذه النافذة للاحتفاظ بالصورة دون تحليل.',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: language,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: tr('Langue de traduction', 'لغة الترجمة'),
            ),
            items: const [
              DropdownMenuItem(value: 'fr', child: Text('Français')),
              DropdownMenuItem(value: 'ar', child: Text('العربية')),
            ],
            onChanged: loading
                ? null
                : (value) => setState(() {
                    language = value!;
                    error = extraction = translation = null;
                  }),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: consent,
            onChanged: loading
                ? null
                : (value) => setState(() => consent = value == true),
            title: Text(
              tr(
                'J’accepte d’envoyer cette photo à Google Gemini.',
                'أوافق على إرسال هذه الصورة إلى Google Gemini.',
              ),
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          if (error != null) Semantics(liveRegion: true, child: Text(error!)),
          if (extraction != null) ...[
            const Divider(),
            if (extraction!.isEmpty)
              Text(
                tr(
                  'Aucun texte lisible détecté.',
                  'لم يتم العثور على نص مقروء.',
                ),
              )
            else ...[
              Text(
                tr(
                  'Vérifiez les noms, chiffres et unités sur la photo.',
                  'تحقق من الأسماء والأرقام والوحدات في الصورة.',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                tr('Texte extrait', 'النص المستخرج'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              SelectableText(extraction!),
              const SizedBox(height: 12),
              Text(
                tr('Traduction proposée', 'الترجمة المقترحة'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (translation?.isNotEmpty == true)
                SelectableText(
                  translation!,
                  textDirection: language == 'ar'
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                )
              else
                Text(
                  tr(
                    'Traduction indisponible pour ce texte.',
                    'الترجمة غير متاحة لهذا النص.',
                  ),
                ),
            ],
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Fermer', 'إغلاق')),
      ),
      FilledButton(
        onPressed: consent && !loading ? analyze : null,
        child: Text(tr('Analyser avec Gemini', 'التحليل باستخدام Gemini')),
      ),
    ],
  );
}
