import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../data/hydration_service.dart';

/// Full-bleed translucent white hydration rhythm curve with an equilibrium
/// hairline, highlighted current reading halo dot, and centered pace summary.
/// Renders strictly from real [history] data without any hardcoded samples.
class HydrationWaveChart extends StatelessWidget {
  const HydrationWaveChart({
    super.key,
    required this.history,
    required this.caption,
    this.progressRatio = 0.0,
  });

  final List<HourlyIntake> history;
  final String caption;
  final double progressRatio;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 84,
          width: double.infinity,
          child: CustomPaint(
            painter: _HydrationWavePainter(
              history: history,
              progressRatio: progressRatio,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            caption,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.1,
              color: Color(0xFF42626D),
            ),
          ),
        ),
      ],
    );
  }
}

class _HydrationWavePainter extends CustomPainter {
  const _HydrationWavePainter({
    required this.history,
    required this.progressRatio,
  });

  final List<HourlyIntake> history;
  final double progressRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.50;
    final amplitude = size.height * 0.27;
    final startX = size.width * 0.10;
    final spanW = size.width * 0.80;

    // 1. Subtle horizontal equilibrium hairline across the full width
    final baselinePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), baselinePaint);

    final activeHours = history.where((e) => e.amountMl > 0).toList();
    if (activeHours.isEmpty) {
      // Honest flat baseline when 0 mL has been logged.
      final flatPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          Offset(startX, 0),
          Offset(startX + spanW, 0),
          [
            Colors.white.withValues(alpha: 0.20),
            Colors.white.withValues(alpha: 0.68),
            Colors.white.withValues(alpha: 0.20),
          ],
          const [0.0, 0.5, 1.0],
        );
      canvas.drawLine(
        Offset(startX, midY),
        Offset(startX + spanW, midY),
        flatPaint,
      );
      _drawMarker(canvas, Offset(startX + spanW * 0.12, midY));
      return;
    }

    // 2. Build normalized rhythmic wave samples anchored in actual hourly intake
    final rawValues = activeHours.length == 1
        ? [0.0, activeHours.first.amountMl.toDouble(), 0.0]
        : activeHours.map((e) => e.amountMl.toDouble()).toList();
    final maxVal = math.max(100.0, rawValues.reduce(math.max));

    final points = <Offset>[];
    const samples = 64;

    for (int i = 0; i <= samples; i++) {
      final t = i / samples;
      final scaledIndex = t * (rawValues.length - 1);
      final idxLow = scaledIndex.floor().clamp(0, rawValues.length - 1);
      final idxHigh = scaledIndex.ceil().clamp(0, rawValues.length - 1);
      final frac = scaledIndex - idxLow;
      final smoothFrac = frac * frac * (3 - 2 * frac);
      final interp =
          ui.lerpDouble(rawValues[idxLow], rawValues[idxHigh], smoothFrac) ??
              0.0;

      final norm = (interp / maxVal).clamp(0.0, 1.0);
      final harmonic = math.sin(t * math.pi * 4.0 - 0.65) * 0.25;
      final intakeOffset = (norm - 0.35) * 1.15;
      final envelope = math.sin(t * math.pi).clamp(0.28, 1.0);
      final y = midY - (harmonic + intakeOffset) * amplitude * envelope;

      points.add(Offset(startX + t * spanW, y));
    }

    if (points.length < 2) return;

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final mid = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
      path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);

    final curvePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..shader = ui.Gradient.linear(
        Offset(startX, 0),
        Offset(startX + spanW, 0),
        [
          Colors.white.withValues(alpha: 0.25),
          Colors.white.withValues(alpha: 0.92),
          Colors.white.withValues(alpha: 0.95),
          Colors.white.withValues(alpha: 0.35),
        ],
        const [0.0, 0.16, 0.84, 1.0],
      );
    canvas.drawPath(path, curvePaint);

    // 3. Highlighted current reading marker
    final markerIndex = ((points.length - 1) *
            (0.30 + (progressRatio.clamp(0.0, 1.0) * 0.55)))
        .round()
        .clamp(4, points.length - 4);
    _drawMarker(canvas, points[markerIndex]);
  }

  void _drawMarker(Canvas canvas, Offset point) {
    canvas.drawCircle(
      point,
      13.5,
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      point,
      13.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = Colors.white.withValues(alpha: 0.48),
    );
    canvas.drawCircle(
      point,
      3.8,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _HydrationWavePainter oldDelegate) =>
      oldDelegate.history != history ||
      oldDelegate.progressRatio != progressRatio;
}
