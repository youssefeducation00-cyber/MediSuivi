import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/auth_service.dart';
import 'photo_ocr_dialog.dart';

class PrescriptionCamera extends StatefulWidget {
  const PrescriptionCamera({super.key, this.report = false});
  final bool report;
  @override
  State<PrescriptionCamera> createState() => _PrescriptionCameraState();
}

class _PrescriptionCameraState extends State<PrescriptionCamera>
    with WidgetsBindingObserver {
  CameraController? controller;
  List<CameraDescription> cameras = [];
  int index = 0;
  bool firstCamera = true;
  bool busy = false;
  bool initializing = false;
  String? error;
  Uint8List? photo;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initialize();
  }

  Future<void> initialize() async {
    if (initializing) return;
    final token = ++generation;
    setState(() {
      initializing = true;
      error = null;
    });
    CameraController? next;
    try {
      cameras = await availableCameras();
      if (!mounted || token != generation) return;
      if (cameras.isEmpty) throw StateError('no-camera');
      if (firstCamera) {
        final rear = cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
        );
        if (rear >= 0) index = rear;
        firstCamera = false;
      }
      next = CameraController(
        cameras[index % cameras.length],
        ResolutionPreset.high,
        enableAudio: false,
      );
      await next.initialize();
      if (!mounted || token != generation) {
        await next.dispose();
        return;
      }
      controller = next;
    } catch (_) {
      await next?.dispose();
      if (mounted && token == generation) {
        error = tr(
          'Caméra indisponible ou accès refusé. Autorisez la caméra dans votre navigateur ou téléphone, ou importez une photo.',
          'الكاميرا غير متاحة أو تم رفض الإذن. اسمح باستخدامها أو استورد صورة.',
        );
      }
    } finally {
      if (mounted && token == generation) setState(() => initializing = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      generation++;
      initializing = false;
      final previous = controller;
      controller = null;
      previous?.dispose();
    } else if (state == AppLifecycleState.resumed &&
        photo == null &&
        controller == null) {
      initialize();
    }
  }

  Future<void> capture() async {
    if (busy || controller?.value.isInitialized != true) return;
    setState(() => busy = true);
    try {
      final file = await controller!.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 4 * 1024 * 1024) throw StateError('large');
      final previous = controller;
      controller = null;
      await previous?.dispose();
      if (mounted) {
        setState(() {
          photo = bytes;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tr(
            'Photo impossible ou trop volumineuse (4 Mo maximum). Réessayez ou importez un fichier.',
            'تعذر التقاط الصورة أو تجاوزت 4 ميغابايت. أعد المحاولة أو استورد ملفاً.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.report
          ? tr('Scanner un bilan médical', 'مسح تقرير طبي')
          : tr('Photographier l’ordonnance', 'تصوير الوصفة الطبية'),
    ),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                'Posez le document à plat, éclairez-le et cadrez toute la page. Vérifiez que le texte est lisible.',
                'ضع الوصفة بشكل مسطح وفي إضاءة جيدة وأظهر الصفحة كاملة. تحقق من وضوح النص.',
              ),
            ),
            const SizedBox(height: 12),
            if (initializing) const CircularProgressIndicator(),
            if (photo != null)
              Image.memory(photo!, height: 340, fit: BoxFit.contain)
            else if (controller?.value.isInitialized == true)
              SizedBox(height: 300, child: CameraPreview(controller!)),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (!initializing && controller == null && photo == null)
              TextButton(
                onPressed: initialize,
                child: Text(tr('Réessayer', 'إعادة المحاولة')),
              ),
            Text(
              tr(
                'L’analyse est facultative et demande votre accord.',
                'التحليل اختياري ويتطلب موافقتك.',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: Text(tr('Annuler', 'إلغاء')),
      ),
      if (photo == null) ...[
        if (cameras.length > 1)
          IconButton(
            tooltip: tr('Changer de caméra', 'تغيير الكاميرا'),
            icon: const Icon(Icons.flip_camera_ios_outlined),
            onPressed: busy || initializing
                ? null
                : () async {
                    final previous = controller;
                    controller = null;
                    await previous?.dispose();
                    index = (index + 1) % cameras.length;
                    if (mounted) initialize();
                  },
          ),
        ElevatedButton.icon(
          onPressed: busy || controller?.value.isInitialized != true
              ? null
              : capture,
          icon: const Icon(Icons.camera_alt_outlined),
          label: Text(tr('Prendre la photo', 'التقاط الصورة')),
        ),
      ] else ...[
        if (AuthService.instance.role == 'patient')
          TextButton(
            onPressed: () => showPhotoOcrDialog(context, photo!),
            child: Text(tr('Lire et traduire', 'قراءة وترجمة')),
          ),
        TextButton(
          onPressed: () {
            setState(() => photo = null);
            initialize();
          },
          child: Text(tr('Reprendre', 'إعادة التصوير')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, photo),
          child: Text(tr('Utiliser cette photo', 'استخدام الصورة')),
        ),
      ],
    ],
  );
}
