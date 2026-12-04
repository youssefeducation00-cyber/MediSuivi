import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/auth_service.dart';

class MessageText extends StatefulWidget {
  const MessageText({
    super.key,
    required this.questionId,
    required this.original,
    this.revision,
    this.messageId,
  });
  final String questionId, original;
  final int? revision, messageId;

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  String? translated;
  bool showOriginal = false;
  bool inaccessible = false;
  int _loadGeneration = 0;
  static final _firstLetter = RegExp(r'\p{L}', unicode: true);
  static final _rtlLetter = RegExp(
    r'[\p{Script=Arabic}\p{Script=Hebrew}]',
    unicode: true,
  );

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant MessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.questionId != widget.questionId ||
        oldWidget.messageId != widget.messageId ||
        oldWidget.revision != widget.revision ||
        oldWidget.original != widget.original) {
      translated = null;
      showOriginal = inaccessible = false;
      load();
    }
  }

  Future<void> load() async {
    final generation = ++_loadGeneration;
    try {
      final result = await AuthService.instance.api(
        'questions/${widget.questionId}/message-translation',
        body: {
          'language': isArabic ? 'ar' : 'fr',
          if (widget.messageId != null) 'message_id': widget.messageId,
          if (widget.revision != null) 'revision': widget.revision,
        },
      );
      final text = result['text'];
      if (mounted &&
          generation == _loadGeneration &&
          text is String &&
          text.isNotEmpty &&
          text != widget.original) {
        setState(() => translated = text);
      }
    } on AuthFailure catch (e) {
      if (mounted &&
          generation == _loadGeneration &&
          [401, 403, 404].contains(e.status)) {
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
    final firstLetter = _firstLetter.stringMatch(visible);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          visible,
          textDirection: firstLetter != null && _rtlLetter.hasMatch(firstLetter)
              ? TextDirection.rtl
              : TextDirection.ltr,
        ),
        if (translated != null)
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
