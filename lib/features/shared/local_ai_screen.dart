import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/care_plan.dart';
import '../../core/health_summary.dart';
import '../../core/measurement_format.dart';
import '../../core/widgets/language_button.dart';

class LocalAiScreen extends StatefulWidget {
  const LocalAiScreen({super.key});
  @override
  State<LocalAiScreen> createState() => _LocalAiScreenState();
}

class _LocalAiScreenState extends State<LocalAiScreen> {
  static const _channel = MethodChannel('medisuivi/local_ai');
  static Future<void>? _pendingRelease;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <({bool user, String text})>[];
  bool _ready = false, _busy = true, _generating = false;
  bool _hasPatientContext = false;
  bool _closing = false;
  Future<dynamic>? _nativeOperation;
  Object? _error;
  int? _answerIndex;
  String? _retryMessage;
  static final _arabicLetters = RegExp(r'[\u0620-\u064a\u066e-\u06d3]');
  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_onNativeEvent);
    _initialize();
  }

  Future<dynamic> _onNativeEvent(MethodCall call) async {
    if (call.method != 'partial' || !mounted || !_generating ||
        _hasPatientContext) {
      return null;
    }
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
      await _pendingRelease;
      if (_closing) return;
      final ready = await _track(_channel.invokeMethod<bool>('initialize')) ?? false;
      if (mounted) setState(() => _ready = ready);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<T> _track<T>(Future<T> operation) {
    _nativeOperation = operation;
    return operation;
  }

  void _showError(Object e) {
    if (!mounted) return;
    setState(() => _error = e);
  }

  String _errorText(Object error) {
    if (error is PlatformException) {
      if (error.code == 'GENERATION_TIMEOUT') {
        return tr(
          'MedGemma a pris trop de temps. Vous pouvez réessayer avec une question plus courte.',
          'استغرق MedGemma وقتًا طويلاً. يمكنك المحاولة بسؤال أقصر.',
        );
      }
      if (!isArabic) return error.message ?? error.code;
      return switch (error.code) {
        'BUSY' => 'هناك عملية جارية. انتظر حتى تنتهي.',
        'NO_FINAL' => 'لم يُنتج المساعد إجابة. جرّب رسالة أقصر أو ابدأ محادثة جديدة.',
        'MESSAGE_TOO_LONG' => 'اختصر رسالتك لإضافة بيانات ملفك الصحي.',
        _ => 'تعذّر إكمال العملية. أعد المحاولة.',
      };
    }
    return tr('Moteur local indisponible. Relancez l’application.',
        'المحرك المحلي غير متاح. أعد تشغيل التطبيق.');
  }

  Future<void> _reset() async {
    setState(() { _busy = true; _error = null; });
    try {
      await _track(_channel.invokeMethod<void>('reset'));
      _hasPatientContext = false;
      if (mounted) {
        setState(() {
          _messages.clear();
          _input.clear();
          _retryMessage = null;
        });
      }
    } catch (e) { _showError(e); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) {
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    }
  });

  Future<void> _showPreparationChecklist() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr('Préparer mon rendez-vous', 'الاستعداد لموعدي الطبي')),
      content: SingleChildScrollView(
        child: Text(tr(
          '• Motif de la visite : notez ce qui vous préoccupe le plus.\n\n'
          '• Symptômes : indiquez quand ils ont commencé, comment ils évoluent et leur effet au quotidien.\n\n'
          '• À apporter : liste de vos médicaments et allergies, ordonnances, mesures et résultats utiles.\n\n'
          '• Questions : notez ce que vous souhaitez comprendre ou décider avec le médecin.',
          '• سبب الزيارة: دوّن أكثر ما يشغلك.\n\n'
          '• الأعراض: سجّل متى بدأت وكيف تغيّرت وكيف تؤثر على حياتك اليومية.\n\n'
          '• ما تحضره: قائمة الأدوية والحساسيات والوصفات والقياسات والنتائج ذات الصلة.\n\n'
          '• الأسئلة: دوّن ما تريد فهمه أو مناقشته مع الطبيب.',
        )),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    ),
  );

  String _patientSummary(AppStore store) {
    String excerpt(Object? value, int limit) => String.fromCharCodes(
      (value ?? '')
          .toString()
          .replaceAll(RegExp(r'[<>\s]+'), ' ')
          .trim()
          .runes
          .take(limit),
    );
    final plan = CarePlan(store);
    final data = store.data;
    final diseases = AppStore.supportedDiseases
        .where((name) => data['selection:/diseases:$name'] == true)
        .map(diseaseLabel);
    final allergies = store.list('record:Allergies')
        .map((row) => excerpt(
          row['specific_allergen'] ?? row['allergen'] ?? row['name'],
          45,
        ))
        .where((label) => label.isNotEmpty)
        .take(4);
    final treatments = store.list('treatments')
        .where((row) => row['active'] != false && plan.title(row).trim().isNotEmpty)
        .map((row) => excerpt('${plan.title(row)} ${row['dosage'] ?? ''}', 65))
        .take(4);
    final measures = HealthSummary(store, days: 30).measures.take(3);
    return [
      if (diseases.isNotEmpty)
        '${tr('Maladies déclarées', 'الأمراض المسجلة')} : ${diseases.join(', ')}',
      if (allergies.isNotEmpty)
        '${tr('Allergies déclarées', 'الحساسيات المسجلة')} : ${allergies.join(', ')}',
      if (treatments.isNotEmpty)
        '${tr('Traitements actifs', 'العلاجات الحالية')} : ${treatments.join(', ')}',
      if (measures.isNotEmpty) tr('Mesures récentes', 'القياسات الأخيرة'),
      for (final row in measures)
        '${measurementDay(row['date'] as String)} · ${excerpt(measurementLabel(row), 80)}',
    ].join('\n');
  }

  Future<void> _sendWithPatientData() async {
    final store = AppStore.instance;
    if (_busy || !_ready || store.role != 'patient') return;
    final snapshot = store.data;
    final summary = _patientSummary(store);
    final draft = _input.text.trim();
    final text = draft.isNotEmpty ? draft : tr(
        'Aide-moi à préparer ma consultation à partir de ces informations.',
        'ساعدني في التحضير لموعدي الطبي بالاستناد إلى هذه المعلومات.',
      );
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Utiliser mon dossier', 'استخدام ملفي الصحي')),
        content: SingleChildScrollView(child: Text(summary.isEmpty
            ? tr('Votre dossier ne contient aucune donnée à inclure.',
                'لا يتضمن ملفك بيانات لإضافتها.')
            : tr(
                'Ces informations seront utilisées par MedGemma sur cet appareil pour cette seule réponse.\n\n$summary',
                'سيستخدم MedGemma هذه المعلومات على هذا الجهاز لهذه الإجابة فقط.\n\n$summary',
              ))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          if (summary.isNotEmpty)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(tr('Autoriser et envoyer', 'السماح والإرسال')),
            ),
        ],
      ),
    );
    if (!mounted ||
        approved != true ||
        store.role != 'patient' ||
        !identical(snapshot, store.data)) {
      return;
    }
    await _send(contextData: summary, message: text);
  }

  Future<void> _send({String? contextData, String? message}) async {
    final text = message ?? _input.text.trim();
    if (_closing || _busy || !_ready || text.isEmpty) return;
    final request = contextData == null ? text :
        '$text\n\nDossier déclaré :\n$contextData';
    if (request.length > 4000) {
      _showError(PlatformException(
        code: 'MESSAGE_TOO_LONG',
        message: 'Raccourcissez votre message pour inclure les données de votre dossier.',
      ));
      return;
    }
    final preview = contextData == null ? '' : tr(
      'Récapitulatif à montrer au médecin\n\n$contextData',
      'ملخص لعرضه على الطبيب\n\n$contextData',
    );
    var needsRetry = true;
    setState(() {
      if (_retryMessage == text && _messages.isNotEmpty) {
        _messages.removeLast();
        _messages.removeLast();
      }
      _retryMessage = null;
      _messages.add((user: true, text: text));
      _answerIndex = _messages.length;
      _messages.add((user: false, text: preview));
      _input.clear(); _busy = true; _generating = true; _error = null;
    });
    _scrollDown();
    try {
      if (_hasPatientContext) {
        await _track(_channel.invokeMethod<void>('reset'));
        _hasPatientContext = false;
        if (_closing) return;
      }
      _hasPatientContext = contextData != null;
      final reply = await _track(_channel.invokeMapMethod<String, dynamic>(
        'generate',
        {
          'message': request,
          'responseLanguage': isArabic || _arabicLetters.hasMatch(text) ? 'ar' : 'fr',
        },
      ));
      if (!mounted || _closing) return;
      var answer = (reply?['text'] as String? ?? '').trim();
      needsRetry = answer.isEmpty || reply?['interrupted'] == true;
      if (answer.isEmpty) {
        answer = preview.isNotEmpty ? preview :
            tr('MedGemma n’a pas pu répondre. Essayez une question plus courte.',
                'تعذّر على MedGemma الإجابة. جرّب سؤالاً أقصر.');
      } else if (reply?['interrupted'] == true) {
        answer = preview.isNotEmpty ? preview :
            '$answer\n\n${tr('Réponse interrompue.', 'تم إيقاف الإجابة.')}';
      }
      setState(() {
        final index = _answerIndex;
        if (index != null) _messages[index] = (user: false, text: answer);
      });
    } catch (e) { _showError(e); }
    finally {
      if (_hasPatientContext && !_closing) {
        try {
          await _track(_channel.invokeMethod<void>('reset'));
          _hasPatientContext = false;
        } catch (e) {
          _showError(e);
        }
      }
      if (mounted && !_closing) {
        setState(() {
          final index = _answerIndex;
          if (needsRetry && index != null) {
            if (_messages[index].text.isEmpty) {
              _messages.removeRange(index - 1, index + 1);
            } else {
              _retryMessage = text;
            }
            if (message == null && _input.text.isEmpty) _input.text = text;
          }
          _answerIndex = null; _busy = false; _generating = false;
        });
        _scrollDown();
      }
    }
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    if (_supported && _nativeOperation != null) {
      if (_generating) {
        _channel.invokeMethod<void>('cancel').catchError((Object _) {});
      }
      _pendingRelease = _releaseAfter(_nativeOperation!);
    }
    _channel.setMethodCallHandler(null);
  }

  @override
  void dispose() {
    _close();
    _input.dispose(); _scroll.dispose();
    super.dispose();
  }

  static Future<void> _releaseAfter(Future<dynamic> operation) async {
    try {
      await operation;
    } catch (_) {
      // A failed or cancelled operation still needs to release the model.
    }
    try {
      await _channel.invokeMethod<void>('release');
    } catch (_) {
      // The native channel may already have been detached.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _close();
      },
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
              child: Text(tr(
                  'Préparez votre consultation avec MedGemma. Les réponses sont générées par IA et non validées par un médecin.',
                  'استعد لموعدك الطبي مع MedGemma. يولّد الذكاء الاصطناعي الإجابات دون مراجعة طبيب.'),
                style: Theme.of(context).textTheme.bodySmall),
            ),
            if (!_supported)
              Padding(padding: const EdgeInsets.all(20), child: Text(tr(
                  'Utilisez un appareil Android ou iOS pour le modèle local.',
                  'استخدم جهاز أندرويد أو iOS لتشغيل النموذج محلياً.'))),
            if (_supported && !_ready && !_busy)
              Padding(padding: const EdgeInsets.all(20), child: Column(children: [
                Text(tr('Le modèle intégré n’a pas pu démarrer. Consultez le message ci-dessous puis réessayez.',
                    'تعذر تشغيل النموذج المدمج. راجع الرسالة أدناه ثم أعد المحاولة.')),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: _initialize, icon: const Icon(Icons.refresh),
                    label: Text(tr('Réessayer', 'إعادة المحاولة'))),
              ])),
            if (_messages.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: OutlinedButton.icon(
                  onPressed: _showPreparationChecklist,
                  icon: const Icon(Icons.event_note_outlined),
                  label: Text(tr('Préparer mon rendez-vous', 'الاستعداد لموعدي الطبي')),
                ),
              ),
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
                      textDirection: _arabicLetters.hasMatch(m.text)
                          ? TextDirection.rtl : TextDirection.ltr),
                  ),
                );
              },
            )),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(12),
                child: SelectableText(_errorText(_error!), style: TextStyle(color: colors.error))),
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
            if (_ready && !_busy && AppStore.instance.role == 'patient')
              TextButton.icon(
                onPressed: _sendWithPatientData,
                icon: const Icon(Icons.folder_shared_outlined),
                label: Text(tr('Envoyer avec mon dossier', 'الإرسال مع ملفي الصحي')),
              ),
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: TextField(
                  controller: _input, enabled: _ready && !_busy,
                  minLines: 1, maxLines: 4, maxLength: 4000,
                  decoration: InputDecoration(hintText: tr('Motif du rendez-vous ou question…', 'سبب الموعد أو سؤالك…'),
                    border: const OutlineInputBorder(), counterText: ''),
                )),
                IconButton(onPressed: _ready && !_busy ? _send : null,
                    tooltip: tr('Envoyer', 'إرسال'), icon: const Icon(Icons.arrow_upward_rounded)),
              ],
            )),
          ]),
        ),
      ),
    );
  }
}
