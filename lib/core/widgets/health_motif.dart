import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Decorative orbit and pulse; no measurement is represented.
class HealthMotif extends StatelessWidget {
  const HealthMotif({super.key, this.color = const Color(0xFFBFEADC)});
  final Color color;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(child: CustomPaint(painter: _OrbitPainter(color))),
  );
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 240, size.height / 240);
    final pen = Paint()
      ..color = color.withValues(alpha: .20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final radius in [62.0, 90.0, 118.0]) {
      canvas.drawCircle(const Offset(120, 120), radius, pen);
    }
    canvas.drawCircle(
      const Offset(120, 120),
      46,
      Paint()..color = color.withValues(alpha: .08),
    );
    for (final angle in [-.7, 1.8, 3.6]) {
      canvas.drawCircle(
        Offset(120 + 90 * math.cos(angle), 120 + 90 * math.sin(angle)),
        5,
        Paint()..color = color.withValues(alpha: .6),
      );
    }
    final pulse = Path()
      ..moveTo(76, 123)
      ..lineTo(98, 123)
      ..lineTo(110, 99)
      ..lineTo(126, 142)
      ..lineTo(140, 113)
      ..lineTo(150, 123)
      ..lineTo(165, 123);
    canvas.drawPath(
      pulse,
      Paint()
        ..color = color.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => color != oldDelegate.color;
}
