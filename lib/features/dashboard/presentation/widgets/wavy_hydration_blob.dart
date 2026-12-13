import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Scalloped wavy water-filled hero gauge matching `apple-health-ios27-preview.html`:
/// radial aura, translucent vessel, dual dry (#1D7FE0) / wet (#FFFFFF) text
/// clipped to the live animated liquid wave, and white inner contour rim.
class WavyHydrationBlob extends StatefulWidget {
  const WavyHydrationBlob({
    super.key,
    required this.intakeMl,
    required this.progressRatio,
    this.size = 264,
    this.onTap,
  });

  final int intakeMl;
  final double progressRatio;
  final double size;
  final VoidCallback? onTap;

  @override
  State<WavyHydrationBlob> createState() => _WavyHydrationBlobState();
}

class _WavyHydrationBlobState extends State<WavyHydrationBlob>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = widget.progressRatio.clamp(0.0, 1.0);

    return Semantics(
      label: '${widget.intakeMl} ml today',
      button: widget.onTap != null,
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Soft radial aura (`arc-aura-light`)
            Container(
              width: widget.size * 0.88,
              height: widget.size * 0.88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.24, -0.16),
                  radius: 0.74,
                  colors: [
                    const Color(0xFF38A5FA).withValues(alpha: 0.22),
                    const Color(0xFF7DA5F8).withValues(alpha: 0.14),
                    const Color(0xFF6EE1D2).withValues(alpha: 0.10),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.36, 0.58, 1.0],
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _waveController,
              builder: (context, _) {
                final phase = _waveController.value * 2 * math.pi;
                return CustomPaint(
                  size: Size.square(widget.size),
                  painter: _WavyBlobPainter(
                    intakeMl: widget.intakeMl,
                    progressRatio: ratio,
                    wavePhase: phase,
                  ),
                );
              },
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _WavyBlobPainter extends CustomPainter {
  const _WavyBlobPainter({
    required this.intakeMl,
    required this.progressRatio,
    required this.wavePhase,
  });

  final int intakeMl;
  final double progressRatio;
  final double wavePhase;

  Path _buildScallopedPath(Size size, {double scale = 1.0}) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final baseR = size.width * 0.41 * scale;
    final lobeAmp = size.width * 0.046 * scale;
    const lobes = 9;
    const steps = 180;

    final path = Path();
    for (int i = 0; i <= steps; i++) {
      final theta = (i / steps) * 2 * math.pi - math.pi / 2;
      final r = baseR + lobeAmp * math.cos(lobes * theta);
      final x = cx + r * math.cos(theta);
      final y = cy + r * math.sin(theta);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  Path _buildWavePath(Size size, double waterTopY, double phaseOffset, double amp) {
    final path = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 4) {
      final y = waterTopY +
          math.sin((x / size.width) * 2 * math.pi + wavePhase + phaseOffset) *
              amp;
      path.lineTo(x, y);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    return path;
  }

  void _paintLabels(Canvas canvas, Size size, Color numColor, Color unitColor) {
    final numPainter = TextPainter(
      text: TextSpan(
        text: '$intakeMl',
        style: TextStyle(
          fontFamily: kIsWeb ? 'Segoe UI' : null,
          fontSize: 50,
          fontWeight: FontWeight.w700,
          height: 1.0,
          letterSpacing: -1.5,
          color: numColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final unitPainter = TextPainter(
      text: TextSpan(
        text: 'ml today',
        style: TextStyle(
          fontFamily: kIsWeb ? 'Segoe UI' : null,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: unitColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final center = Offset(size.width / 2, size.height / 2);
    numPainter.paint(
      canvas,
      Offset(center.dx - numPainter.width / 2, center.dy - 30),
    );
    unitPainter.paint(
      canvas,
      Offset(center.dx - unitPainter.width / 2, center.dy + 24),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final blobPath = _buildScallopedPath(size);
    final innerContourPath = _buildScallopedPath(size, scale: 0.91);

    // 1. Translucent empty vessel + border
    canvas.drawPath(
      blobPath,
      Paint()..color = const Color(0xFF2E98E6).withValues(alpha: 0.13),
    );
    canvas.drawPath(
      blobPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFF2E98E6).withValues(alpha: 0.34),
    );

    // 2. Dry text layer (#1D7FE0)
    _paintLabels(
      canvas,
      size,
      const Color(0xFF1D7FE0),
      const Color(0xFF1D7FE0).withValues(alpha: 0.85),
    );

    // 3. Clipped liquid water fill + white inner contour + wet white text
    final effectiveFill = progressRatio.clamp(0.0, 1.0);
    if (effectiveFill > 0.0) {
      final waterTopY = size.height * (0.92 - (effectiveFill * 0.82));
      final backWave = _buildWavePath(size, waterTopY - 3.0, 1.4, 4.8);
      final frontWave = _buildWavePath(size, waterTopY, 0.0, 5.2);

      canvas.save();
      canvas.clipPath(blobPath);

      canvas.drawPath(
        backWave,
        Paint()..color = const Color(0xFF5AB9FA).withValues(alpha: 0.55),
      );

      final frontPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: effectiveFill >= 1.0
              ? const [Color(0xFF2DD4BF), Color(0xFF0EA5E9), Color(0xFF2563EB)]
              : const [Color(0xFF38A3EE), Color(0xFF2B93E4), Color(0xFF2282D8)],
        ).createShader(Offset.zero & size);
      canvas.drawPath(frontWave, frontPaint);

      // Clip to front water wave for inner white contour + wet white text
      canvas.clipPath(frontWave);
      canvas.drawPath(
        innerContourPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.65),
      );
      _paintLabels(
        canvas,
        size,
        Colors.white,
        Colors.white.withValues(alpha: 0.92),
      );

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _WavyBlobPainter oldDelegate) =>
      oldDelegate.intakeMl != intakeMl ||
      oldDelegate.progressRatio != progressRatio ||
      oldDelegate.wavePhase != wavePhase;
}
