import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_language.dart';
import '../../core/widgets/language_button.dart';

class LocalAiScreen extends StatefulWidget {
  const LocalAiScreen({super.key});
  @override
  State<LocalAiScreen> createState() => _LocalAiScreenState();
}

class _LocalAiScreenState extends State<LocalAiScreen> {
  static const _channel = MethodChannel('medisuivi/local_ai');
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <({bool user, String text})>[];
  bool _ready = false, _busy = true, _generating = false;
  String? _error;
  int? _answerIndex;
  bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_onNativeEvent);
    _initialize();
  }

  Future<dynamic> _onNativeEvent(MethodCall call) async {
    if (call.method != 'partial' || !mounted || !_generating) return null;
    final index = _answerIndex;
    final text = call.arguments;
    if (index != null && text is String && index < _messages.length) {
      setState(() => _messages[index] = (user: false, text: text));
      _scrollDown();
    }
    return null;
  }

  Future<void> _initialize() async {
    setState(() { _busy = true; _error = null; });
    if (!_supported) {
      setState(() => _busy = false);
      return;
    }
    try {
      final ready = await _channel.invokeMethod<bool>('initialize') ?? false;
      if (mounted) setState(() => _ready = ready);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(Object e) {
    if (!mounted) return;
    setState(() => _error = e is PlatformException
        ? e.message ?? e.code
        : tr('Moteur local indisponible. Relancez l’application.', 'المحرك المحلي غير متاح. أعد تشغيل التطبيق.'));
  }

  Future<void> _reset() async {
    setState(() { _busy = true; _error = null; });
    try {
      await _channel.invokeMethod<void>('reset');
      if (mounted) setState(() { _messages.clear(); _input.clear(); });
    } catch (e) { _showError(e); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) {
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    }
  });

  Future<void> _send() async {
    final text = _input.text.trim();
    if (_busy || !_ready || text.isEmpty) return;
    setState(() {
      _messages.add((user: true, text: text));
      _answerIndex = _messages.length;
      _messages.add((user: false, text: ''));
      _input.clear(); _busy = true; _generating = true; _error = null;
    });
    _scrollDown();
    try {
      final reply = await _channel.invokeMapMethod<String, dynamic>('generate', {'message': text});
      if (!mounted) return;
      var answer = (reply?['text'] as String? ?? '').trim();
      if (answer.isEmpty) {
        answer = tr('Aucune réponse finale obtenue dans la limite. Essayez une question plus courte ou une nouvelle conversation.',
            'لم يتم الحصول على إجابة نهائية ضمن الحد. حاول طرح سؤال أقصر أو بدء محادثة جديدة.');
      } else if (reply?['interrupted'] == true) {
        answer += '\n\n${tr('Réponse interrompue.', 'تم إيقاف الإجابة.')}';
      }
      setState(() {
        final index = _answerIndex;
        if (index != null) _messages[index] = (user: false, text: answer);
      });
    } catch (e) { _showError(e); }
    finally {
      if (mounted) {
        setState(() {
          final index = _answerIndex;
          if (index != null && _messages[index].text.isEmpty) _messages.removeAt(index);
          _answerIndex = null; _busy = false; _generating = false;
        });
        _scrollDown();
      }
    }
  }

  @override
  void dispose() {
    // The UI prevents leaving while native work is running. No model or chat is uploaded.
    if (_supported) {
      _channel.invokeMethod<void>('release').catchError((Object _) {});
    }
    _channel.setMethodCallHandler(null);
    _input.dispose(); _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Assistant IA', 'مساعد الذكاء الاصطناعي')),
          actions: [
            const LanguageButton(),
            IconButton(
              tooltip: tr('Nouvelle conversation', 'محادثة جديدة'),
              onPressed: _ready && !_busy ? _reset : null,
              icon: const Icon(Icons.add_comment_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr('MedGemma local · Réponses générées par IA, non validées par un médecin.',
                  'MedGemma محلي · إجابات مولدة بالذكاء الاصطناعي وغير معتمدة من طبيب.'),
                style: Theme.of(context).textTheme.bodySmall),
            ),
            if (!_supported)
              Padding(padding: const EdgeInsets.all(20), child: Text(tr(
                  'Utilisez votre téléphone Android pour le modèle local.',
                  'استخدم هاتف أندرويد لتشغيل النموذج محلياً.'))),
            if (_supported && !_ready && !_busy)
              Padding(padding: const EdgeInsets.all(20), child: Column(children: [
                Text(tr('Le modèle intégré n’a pas pu démarrer. Consultez le message ci-dessous puis réessayez.',
                    'تعذر تشغيل النموذج المدمج. راجع الرسالة أدناه ثم أعد المحاولة.')),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: _initialize, icon: const Icon(Icons.refresh),
                    label: Text(tr('Réessayer', 'إعادة المحاولة'))),
              ])),
            Expanded(child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final m = _messages[index];
                if (m.text.isEmpty) return const SizedBox.shrink();
                return Align(
                  alignment: m.user ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 650),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: m.user ? colors.primaryContainer : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(18)),
                    child: SelectableText(m.text,
                      textDirection: RegExp(r'[\u0600-\u06ff]').hasMatch(m.text)
                          ? TextDirection.rtl : TextDirection.ltr),
                  ),
                );
              },
            )),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(12),
                child: SelectableText(_error!, style: TextStyle(color: colors.error))),
            if (_busy)
              Padding(padding: const EdgeInsets.all(12), child: Row(children: [
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Expanded(child: Text(_generating
                    ? tr('Réponse en cours…', 'جار كتابة الإجابة…')
                    : tr('Préparation de MedGemma… La première ouverture peut prendre plusieurs minutes.', 'جار تجهيز MedGemma… قد يستغرق الفتح الأول عدة دقائق.'))),
                if (_generating) TextButton(
                  onPressed: () async {
                    try { await _channel.invokeMethod<void>('cancel'); }
                    catch (e) { _showError(e); }
                  }, child: Text(tr('Arrêter', 'إيقاف'))),
              ])),
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: TextField(
                  controller: _input, enabled: _ready && !_busy,
                  minLines: 1, maxLines: 4, maxLength: 4000,
                  decoration: InputDecoration(hintText: tr('Votre message…', 'رسالتك…'),
                    border: const OutlineInputBorder(), counterText: ''),
                )),
                IconButton(onPressed: _ready && !_busy ? _send : null,
                    tooltip: tr('Envoyer', 'إرسال'), icon: const Icon(Icons.send_rounded)),
              ],
            )),
          ]),
        ),
      ),
    );
  }
}
