import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import 'message_text.dart';
import '../../core/auth_service.dart';

class PrivateConversationScreen extends StatefulWidget {
  const PrivateConversationScreen({
    super.key,
    required this.questionId,
    required this.senderRole,
    required this.readOnly,
  });

  final String questionId, senderRole;
  final bool readOnly;

  @override
  State<PrivateConversationScreen> createState() =>
      _PrivateConversationScreenState();
}

class _PrivateConversationScreenState extends State<PrivateConversationScreen> {
  final auth = AuthService.instance;
  final composer = TextEditingController();
  final messages = <int, Map<String, dynamic>>{};
  late final Timer timer;
  String? error;
  Map<String, dynamic>? answer;
  bool loading = false, sending = false, available = false, older = false;
  bool hasFullHistory = false;
  late bool readOnly = widget.readOnly;
  String get path => 'questions/${widget.questionId}/private-messages';

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (ModalRoute.of(context)?.isCurrent == true) load();
    });
  }

  @override
  void dispose() {
    timer.cancel();
    composer.dispose();
    super.dispose();
  }

  void failure(Object failure) {
    if (!mounted) return;
    setState(() {
      error = uiError(failure);
      if (failure is AuthFailure &&
          [null, 401, 403, 404].contains(failure.status)) {
        messages.clear();
        answer = null;
        available = older = false;
        hasFullHistory = false;
      }
    });
  }

  Future<void> load({bool history = false}) async {
    if (loading || sending) return;
    setState(() => loading = true);
    try {
      final result = history
          ? {'results': await auth.apiList(path)}
          : await auth.api(path, method: 'GET');
      if (!mounted) return;
      setState(() {
        error = null;
        available = true;
        if (!history) answer = result['answer'] as Map<String, dynamic>?;
        if (result['read_only'] is bool) readOnly = result['read_only'] as bool;
        if (history) hasFullHistory = true;
        older = result['next'] != null && !hasFullHistory;
        for (final row
            in (result['results'] as List).cast<Map<String, dynamic>>()) {
          messages[row['id'] as int] = row;
        }
      });
    } catch (e) {
      failure(e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> send() async {
    final text = composer.text.trim();
    if (!available || readOnly || loading || sending || text.isEmpty) return;
    setState(() => sending = true);
    try {
      final message = await auth.api(path, body: {'text': text});
      if (!mounted) return;
      setState(() {
        messages[message['id'] as int] = message;
        error = null;
        composer.clear();
      });
    } catch (e) {
      failure(e);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ids = messages.keys.toList()..sort((a, b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Conversation privée', 'محادثة خاصة')),
        actions: [
          IconButton(
            tooltip: tr('Actualiser', 'تحديث'),
            onPressed: loading || sending ? null : () => load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Semantics(liveRegion: true, child: Text(error!)),
              ),
            if (loading) const LinearProgressIndicator(),
            if (older)
              TextButton(
                onPressed: loading || sending
                    ? null
                    : () => load(history: true),
                child: Text(
                  tr('Afficher les messages précédents', 'عرض الرسائل السابقة'),
                ),
              ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                reverse: true,
                itemCount: ids.length + (answer == null ? 0 : 1),
                itemBuilder: (context, index) {
                  final firstAnswer = index == ids.length;
                  final row = firstAnswer
                      ? {...answer!, 'sender_role': 'specialist'}
                      : messages[ids[index]]!;

                  final mine = row['sender_role'] == widget.senderRole;
                  return Align(
                    alignment: mine
                        ? AlignmentDirectional.centerEnd
                        : AlignmentDirectional.centerStart,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              mine
                                  ? tr('Vous', 'أنت')
                                  : widget.senderRole == 'patient'
                                  ? tr('Médecin', 'الطبيب')
                                  : tr('Patient', 'المريض'),
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            if (mine)
                              SelectableText(row['text'] as String)
                            else
                              MessageText(
                                key: ValueKey((
                                  widget.questionId,
                                  firstAnswer,
                                  row['id'],
                                  isArabic,
                                )),
                                questionId: widget.questionId,
                                messageId: firstAnswer ? null : ids[index],
                                revision: firstAnswer
                                    ? row['revision'] as int
                                    : null,
                                original: row['text'] as String,
                                patient: widget.senderRole == 'patient',
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (available && readOnly)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(tr('Conversation clôturée', 'المحادثة مغلقة')),
              ),
            if (available && !readOnly)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: composer,
                        maxLength: 4000,
                        minLines: 1,
                        maxLines: 4,
                        readOnly: sending,
                        decoration: InputDecoration(
                          labelText: tr('Votre message', 'رسالتك'),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Envoyer', 'إرسال'),
                      onPressed: sending || loading ? null : send,
                      icon: const Icon(Icons.send_outlined),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
