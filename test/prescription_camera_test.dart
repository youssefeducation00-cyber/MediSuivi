import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';

class TestCamera extends CameraPlatform {
  bool denied = false;
  bool disposed = false;
  bool? audio;
  final errors = StreamController<CameraErrorEvent>.broadcast();
  @override
  Future<List<CameraDescription>> availableCameras() async {
    if (denied) throw CameraException('CameraAccessDenied', 'denied');
    return [
      const CameraDescription(
        name: 'test',
        lensDirection: CameraLensDirection.back,
        sensorOrientation: 0,
      ),
    ];
  }

  @override
  Future<int> createCamera(
    CameraDescription cameraDescription,
    ResolutionPreset? resolutionPreset, {
    bool enableAudio = false,
  }) async {
    audio = enableAudio;
    return 1;
  }

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();
  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(
        const CameraInitializedEvent(
          1,
          640,
          480,
          ExposureMode.auto,
          false,
          FocusMode.auto,
          false,
        ),
      );
  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => errors.stream;
  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {}
  @override
  Widget buildPreview(int cameraId) => const ColoredBox(color: Colors.black);
  @override
  Future<XFile> takePicture(int cameraId) async => XFile.fromData(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
    ),
    mimeType: 'image/png',
  );
  @override
  Future<void> dispose(int cameraId) async {
    disposed = true;
  }
}

void main() {
  final store = AppStore.instance;
  late TestCamera camera;
  late CameraPlatform previous;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.role = 'patient';
    previous = CameraPlatform.instance;
    camera = TestCamera();
    CameraPlatform.instance = camera;
  });
  tearDown(() {
    CameraPlatform.instance = previous;
  });

  testWidgets('Consent is optional and independently saved', (tester) async {
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/consent'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<SwitchListTile>(find.byType(SwitchListTile))
          .every((w) => !w.value),
      isTrue,
    );
    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    expect(
      store.data['selection:/consent:Partage avec un spécialiste'],
      isTrue,
    );
    expect(store.data['selection:/consent:Documents médicaux'], isNull);
    await tester.ensureVisible(find.text('Enregistrer mes choix et terminer'));
    await tester.tap(find.text('Enregistrer mes choix et terminer'));
    await tester.pumpAndSettle();
    expect(find.text('Votre dossier est prêt'), findsOneWidget);
  });

  testWidgets('A medical report is saved as a selectable patient document', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient/add-document'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scanner un bilan médical'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prendre la photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Utiliser cette photo'));
    await tester.pumpAndSettle();
    expect(store.list('documents'), isEmpty);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final report = store.list('documents').single;
    expect(report['category'], 'medical_report');
    expect(report['text'], 'Bilan médical');
    expect(base64Decode(report['imageBase64'] as String), isNotEmpty);
  });

  testWidgets('Photo preview requires confirmation and survives reload', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/documents-onboarding'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photographier une ordonnance'));
    await tester.pumpAndSettle();
    expect(camera.audio, isFalse);
    await tester.tap(find.text('Prendre la photo'));
    await tester.pumpAndSettle();
    expect(camera.disposed, isTrue);
    expect(store.list('documents'), isEmpty);
    await tester.tap(find.text('Utiliser cette photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    await store.load();
    final doc = store.list('documents').single;
    expect(doc['source'], 'camera');
    expect(base64Decode(doc['imageBase64'] as String), isNotEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient/documents'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ordonnance'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('Camera denied leaves documents unchanged', (tester) async {
    camera.denied = true;
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/documents-onboarding'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photographier une ordonnance'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Caméra indisponible'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(store.list('documents'), isEmpty);
  });
}
