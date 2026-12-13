import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Scalloped wavy water-filled hero gauge matching the Apple Health iOS 27
/// Hydration badge, with live animated liquid wave fill and centered intake readout.
class WavyHydrationBlob extends StatefulWidget {
  const WavyHydrationBlob({
    super.key,
    required this.intakeMl,
    required this.progressRatio,
    this.size = 248,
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
    // Keep text readable inside the blue liquid when intake > 0, and show
    // clean dark-blue text on light water when 0 ml.
    final bool hasLiquid = ratio > 0.18;

    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Soft radial ambient glow behind the scalloped badge
            Container(
              width: widget.size * 0.92,
              height: widget.size * 0.92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF1A84F0).withValues(alpha: 0.16),
                    blurRadius: 48,
                    spreadRadius: 8,
                  ),
                ],
              ),
            ),
            AnimatedBuilder(
              animation: _waveController,
              builder: (context, _) {
                return CustomPaint(
                  size: Size.square(widget.size),
                  painter: _WavyBlobPainter(
                    progressRatio: ratio,
                    wavePhase: _waveController.value * 2 * math.pi,
                  ),
                );
              },
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${widget.intakeMl}',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    letterSpacing: -1.5,
                    color: hasLiquid ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'ml today',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: hasLiquid
                        ? Colors.white.withValues(alpha: 0.92)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WavyBlobPainter extends CustomPainter {
  const _WavyBlobPainter({
    required this.progressRatio,
    required this.wavePhase,
  });

  final double progressRatio;
  final double wavePhase;

  Path _buildScallopedPath(Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final baseR = size.width * 0.42;
    final lobeAmp = size.width * 0.048;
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

  @override
  void paint(Canvas canvas, Size size) {
    final blobPath = _buildScallopedPath(size);

    // 1. Translucent ice-blue shell background
    canvas.drawPath(
      blobPath,
      Paint()..color = const Color(0xFFD5E7FA).withValues(alpha: 0.85),
    );

    // 2. Clipped animated liquid wave fill
    canvas.save();
    canvas.clipPath(blobPath);

    final effectiveFill = progressRatio.clamp(0.0, 1.0);
    if (effectiveFill > 0.0) {
      final waterTopY = size.height * (0.94 - (effectiveFill * 0.86));

      // Back lighter wave crest
      final backWave = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width; x += 4) {
        final y = waterTopY -
            3.5 +
            math.sin((x / size.width) * 2 * math.pi + wavePhase + 1.4) * 5.0;
        backWave.lineTo(x, y);
      }
      backWave
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        backWave,
        Paint()..color = const Color(0xFF60B2FA).withValues(alpha: 0.60),
      );

      // Front vibrant Apple-Health blue liquid gradient
      final frontWave = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width; x += 4) {
        final y = waterTopY +
            math.sin((x / size.width) * 2 * math.pi + wavePhase) * 5.5;
        frontWave.lineTo(x, y);
      }
      frontWave
        ..lineTo(size.width, size.height)
        ..close();

      final liquidPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF2B95F6),
            Color(0xFF157BE8),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawPath(frontWave, liquidPaint);
    }

    canvas.restore();

    // 3. Outer crisp border
    canvas.drawPath(
      blobPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFF8EC5FA).withValues(alpha: 0.75),
    );
  }

  @override
  bool shouldRepaint(covariant _WavyBlobPainter oldDelegate) =>
      oldDelegate.progressRatio != progressRatio ||
      oldDelegate.wavePhase != wavePhase;
}
