// lib/widgets/insights_painters.dart
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../utils/constants.dart';

// ── Health Score Arc (speedometer, 180° sweep) ────────────────────────────────
class ScoreArcPainter extends CustomPainter {
  final double progress;
  final double score;
  final ColorScheme cs;
  ScoreArcPainter({required this.progress, required this.score, required this.cs});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.88;
    final r = size.width * 0.42;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);

    // Track
    final trackPaint = Paint()
      ..color = cs.outline.withAlpha(31)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, trackPaint);

    // Active sweep
    if (progress > 0) {
      final sweep = math.pi * (score.clamp(0, 100) / 100.0) * progress;
      final colors = [AppColors.primaryStart, AppColors.primaryEnd];
      final pts = [0.0, 1.0];
      final shader = ui.Gradient.sweep(
        Offset(cx, cy), colors, pts,
        TileMode.clamp, math.pi, math.pi + math.pi,
      );
      final fgPaint = Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, math.pi, sweep, false, fgPaint);

      // Glow dot at tip
      final tipAngle = math.pi + sweep;
      final tipX = cx + r * math.cos(tipAngle);
      final tipY = cy + r * math.sin(tipAngle);
      final glowPaint = Paint()
        ..color = AppColors.primaryStart.withAlpha(153)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawCircle(Offset(tipX, tipY), 8, glowPaint);
      final dotPaint = Paint()..color = AppColors.primaryStart;
      canvas.drawCircle(Offset(tipX, tipY), 5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(ScoreArcPainter old) =>
      old.progress != progress || old.score != score;
}

// ── Donut Chart Painter ────────────────────────────────────────────────────────
class DonutPainter extends CustomPainter {
  final List<MapEntry<String, double>> segments; // label → amount
  final List<Color> colors;
  final int touchedIndex;
  final double progress;

  DonutPainter({
    required this.segments,
    required this.colors,
    required this.touchedIndex,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (segments.isEmpty) return;
    final total = segments.fold(0.0, (s, e) => s + e.value);
    if (total <= 0) return;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final outerR = math.min(cx, cy) - 4;
    final innerR = outerR * 0.58;
    const gap = 0.03;

    double startAngle = -math.pi / 2;

    for (int i = 0; i < segments.length; i++) {
      final sweep = (segments[i].value / total) * 2 * math.pi * progress - gap;
      if (sweep <= 0) { startAngle += gap; continue; }
      final isTouched = touchedIndex == i;
      final r = isTouched ? outerR + 6 : outerR;
      final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
      final innerRect = Rect.fromCircle(center: Offset(cx, cy), radius: innerR);

      final paint = Paint()
        ..color = (i < colors.length ? colors[i] : Colors.grey)
            .withAlpha(isTouched ? 255 : 191)
        ..style = PaintingStyle.fill;

      final path = Path()
        ..arcTo(rect, startAngle + gap / 2, sweep, false)
        ..arcTo(innerRect, startAngle + sweep + gap / 2, -sweep, false)
        ..close();

      canvas.drawPath(path, paint);

      if (isTouched) {
        final glowPaint = Paint()
          ..color = (i < colors.length ? colors[i] : Colors.grey).withAlpha(77)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
        canvas.drawPath(path, glowPaint);
      }

      startAngle += sweep + gap;
    }
  }

  @override
  bool shouldRepaint(DonutPainter old) =>
      old.progress != progress || old.touchedIndex != touchedIndex;
}

// ── Orbit Dots Painter (empty state) ─────────────────────────────────────────
class OrbitPainter extends CustomPainter {
  final double angle;
  final Color color;
  OrbitPainter({required this.angle, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    const r = 58.0;
    final paint = Paint()..color = color..style = PaintingStyle.fill;
    for (int i = 0; i < 3; i++) {
      final a = angle + (i * 2 * math.pi / 3);
      canvas.drawCircle(Offset(cx + r * math.cos(a), cy + r * math.sin(a)), 4, paint);
    }
  }

  @override
  bool shouldRepaint(OrbitPainter o) => o.angle != angle;
}
