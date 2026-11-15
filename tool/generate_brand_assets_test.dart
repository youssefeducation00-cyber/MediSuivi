import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Export MediSuivi launcher assets from the vector master', () async {
    final svg = File('assets/figma/medisuivi_logo.svg').readAsStringSync();
    final picture = await vg.loadPicture(SvgStringLoader(svg), null);
    Future<Uint8List> render(int size, {bool opaque = false}) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      if (opaque) {
        canvas.drawRect(
          ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
          ui.Paint()..color = const ui.Color(0xFF132F50),
        );
      }
      canvas.scale(size / 1024);
      canvas.drawPicture(picture.picture);
      final drawing = recorder.endRecording();
      final image = await drawing.toImage(size, size);
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
      image.dispose();
      drawing.dispose();
      return bytes;
    }

    final files = <String, int>{
      'web/favicon.png': 32,
      'web/icons/Icon-192.png': 192,
      'web/icons/Icon-512.png': 512,
      'web/icons/Icon-maskable-192.png': 192,
      'web/icons/Icon-maskable-512.png': 512,
      'assets/figma/medisuivi_logo_preview.png': 1024,
      for (final entry in {
        'mdpi': 48,
        'hdpi': 72,
        'xhdpi': 96,
        'xxhdpi': 144,
        'xxxhdpi': 192,
      }.entries)
        'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png':
            entry.value,
    };
    for (final directory in [
      'ios/Runner/Assets.xcassets/AppIcon.appiconset',
      'macos/Runner/Assets.xcassets/AppIcon.appiconset',
    ]) {
      for (final file in Directory(directory).listSync().whereType<File>()) {
        if (!file.path.endsWith('.png')) continue;
        final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
        final frame = await codec.getNextFrame();
        files[file.path] = frame.image.width;
        frame.image.dispose();
        codec.dispose();
      }
    }
    for (final entry in files.entries) {
      File(entry.key).writeAsBytesSync(
        await render(
          entry.value,
          opaque:
              entry.key.startsWith('ios/') || entry.key.contains('maskable'),
        ),
      );
    }
    final png = await render(256);
    final header = ByteData(22)
      ..setUint16(2, 1, Endian.little)
      ..setUint16(4, 1, Endian.little)
      ..setUint16(10, 1, Endian.little)
      ..setUint16(12, 32, Endian.little)
      ..setUint32(14, png.length, Endian.little)
      ..setUint32(18, 22, Endian.little);
    File('windows/runner/resources/app_icon.ico')
        .writeAsBytesSync([...header.buffer.asUint8List(), ...png]);
    picture.picture.dispose();
  });
}
