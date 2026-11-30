import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/auth_service.dart';

class MessageText extends StatefulWidget {
  const MessageText({
    super.key,
    required this.questionId,
    required this.original,
    required this.patient,
    this.revision,
    this.messageId,
  });
  final String questionId, original;
  final int? revision, messageId;
  final bool patient;

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  String? translated;
  bool showOriginal = false;
  bool inaccessible = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await AuthService.instance.api(
        'questions/${widget.questionId}/message-translation',
        body: {
          'language': isArabic ? 'ar' : 'fr',
          if (widget.messageId != null) 'message_id': widget.messageId,
          if (widget.revision != null) 'revision': widget.revision,
        },
      );
      final text = result['text'] as String?;
      if (mounted &&
          text != null &&
          text.isNotEmpty &&
          text != widget.original) {
        setState(() => translated = text);
      }
    } on AuthFailure catch (e) {
      if (mounted && [401, 403, 404].contains(e.status)) {
        setState(() => inaccessible = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (inaccessible) return const SizedBox.shrink();
    final visible = showOriginal
        ? widget.original
        : translated ?? widget.original;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          visible,
          textDirection:
              RegExp(r'^[^a-zA-Z\u0600-\u06FF]*[\u0600-\u06FF]')
                  .hasMatch(visible)
              ? TextDirection.rtl
              : TextDirection.ltr,
        ),
        if (widget.patient && translated != null)
          TextButton(
            onPressed: () => setState(() => showOriginal = !showOriginal),
            child: Text(
              showOriginal
                  ? tr('Voir la traduction', 'عرض الترجمة')
                  : tr('Voir l’original', 'عرض النص الأصلي'),
            ),
          ),
      ],
    );
  }
}
