import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Full-bleed sky-to-ocean backdrop with a crisp high-resolution smart bottle
/// floating in layered foreground water waves and rising droplets.
class WaterBottleStage extends StatefulWidget {
  const WaterBottleStage({
    super.key,
    required this.bottleAssetPath,
    this.onBottleTap,
    this.fillRatio,
  });

  final String bottleAssetPath;
  final VoidCallback? onBottleTap;
  final double? fillRatio;

  @override
  State<WaterBottleStage> createState() => _WaterBottleStageState();
}

class _WaterBottleStageState extends State<WaterBottleStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        // Align waterline dynamically with live bottle fill ratio (or default ~66%).
        final ratio = widget.fillRatio?.clamp(0.0, 1.0);
        final waterSurfaceY =
            ratio != null ? h * (0.76 - 0.18 * ratio) : h * 0.66;
        final bottleHeight = (h * 0.78).clamp(120.0, 380.0);
        final bottleBottom = h * 0.14;

        return AnimatedBuilder(
          animation: _waveController,
          builder: (context, _) {
            final t = _waveController.value * 2 * math.pi;
            final bobY = math.sin(t) * 3.0;

            return Stack(
              fit: StackFit.expand,
              children: [
                // 1. Soft atmospheric ambient curved wave backdrop above water
                CustomPaint(
                  painter: _BackWaterAtmospherePainter(
                    phase: t,
                    waterSurfaceY: waterSurfaceY,
                  ),
                ),

                // 2. Inverted translucent water reflection below the waterline
                Positioned(
                  left: 0,
                  right: 0,
                  top: h - bottleBottom - 10 + bobY,
                  height: bottleHeight * 0.45,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0.22,
                      child: ShaderMask(
                        shaderCallback: (rect) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Colors.transparent],
                        ).createShader(rect),
                        blendMode: BlendMode.dstIn,
                        child: Transform(
                          alignment: Alignment.topCenter,
                          transform: Matrix4.diagonal3Values(1.0, -0.8, 1.0),
                          child: Image.asset(
                            widget.bottleAssetPath,
                            height: bottleHeight * 0.55,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // 3. Crisp 4K Selected Bottle Render
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottleBottom - bobY,
                  height: bottleHeight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: widget.onBottleTap,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        child: Image.asset(
                          widget.bottleAssetPath,
                          key: ValueKey(widget.bottleAssetPath),
                          height: bottleHeight,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    ),
                  ),
                ),

                // 4. Translucent Water Crest & Droplets Flowing ACROSS the Bottle Base
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      size: Size(w, h),
                      painter: _FrontWaterWavesPainter(
                        phase: t,
                        waterSurfaceY: waterSurfaceY,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _BackWaterAtmospherePainter extends CustomPainter {
  const _BackWaterAtmospherePainter({
    required this.phase,
    required this.waterSurfaceY,
  });

  final double phase;
  final double waterSurfaceY;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Gentle luminous swirl ribbon behind bottle
    final swirl = Path()
      ..moveTo(0, waterSurfaceY - 46)
      ..quadraticBezierTo(w * 0.30, waterSurfaceY - 88, w * 0.54, waterSurfaceY - 40)
      ..quadraticBezierTo(w * 0.78, waterSurfaceY - 6, w, waterSurfaceY - 58)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      swirl,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFBCE1FC).withValues(alpha: 0.34),
            const Color(0xFF7CC6F9).withValues(alpha: 0.20),
          ],
        ).createShader(Rect.fromLTWH(0, waterSurfaceY - 90, w, h)),
    );

    // Distant translucent wave behind bottle
    final backWave = Path()..moveTo(0, waterSurfaceY);
    for (double x = 0; x <= w; x += 6) {
      final norm = x / w;
      final dip = math.sin(norm * math.pi) * 14.0;
      final ripple = math.sin(norm * 3.4 * math.pi - phase) * 5.0;
      backWave.lineTo(x, waterSurfaceY - 8 + dip + ripple);
    }
    backWave
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      backWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF6EC1FA).withValues(alpha: 0.55),
            const Color(0xFF3FA0F2).withValues(alpha: 0.78),
          ],
        ).createShader(Rect.fromLTWH(0, waterSurfaceY - 12, w, h)),
    );
  }

  @override
  bool shouldRepaint(covariant _BackWaterAtmospherePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.waterSurfaceY != waterSurfaceY;
}

class _FrontWaterWavesPainter extends CustomPainter {
  const _FrontWaterWavesPainter({
    required this.phase,
    required this.waterSurfaceY,
  });

  final double phase;
  final double waterSurfaceY;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Primary translucent wave wrapping in front of the bottle base
    final wavePath = Path();
    final rimPoints = <Offset>[];
    const step = 4.0;
    for (double x = 0; x <= w + step; x += step) {
      final norm = (x / w).clamp(0.0, 1.0);
      // Slight gentle bowl cradle around the center bottle waist
      final cradle = math.sin(norm * math.pi) * 20.0;
      final motion = math.sin(norm * 2.8 * math.pi + phase) * 5.5 +
          math.cos(norm * 4.5 * math.pi - phase * 0.7) * 2.5;
      final y = waterSurfaceY + cradle + motion;
      final pt = Offset(x.clamp(0.0, w), y);
      rimPoints.add(pt);
      if (x == 0) {
        wavePath.moveTo(pt.dx, pt.dy);
      } else {
        wavePath.lineTo(pt.dx, pt.dy);
      }
    }

    wavePath
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      wavePath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF56BDFC).withValues(alpha: 0.52),
            const Color(0xFF2896F0).withValues(alpha: 0.56),
            const Color(0xFF72C5FA).withValues(alpha: 0.42),
          ],
          stops: const [0.0, 0.42, 1.0],
        ).createShader(Rect.fromLTWH(0, waterSurfaceY - 10, w, h)),
    );

    // 2. Crisp specular white water meniscus highlights across crest
    final rimPath = Path()..moveTo(rimPoints.first.dx, rimPoints.first.dy);
    for (int i = 1; i < rimPoints.length; i++) {
      rimPath.lineTo(rimPoints[i].dx, rimPoints[i].dy);
    }

    canvas.drawPath(
      rimPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.58)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
    );
    canvas.drawPath(
      rimPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white.withValues(alpha: 0.85),
    );

    // Secondary soft subsurface shimmer ribbon below meniscus
    final subPath = Path();
    for (int i = 0; i < rimPoints.length; i++) {
      final p = rimPoints[i];
      final yOff = 10 + math.sin((i / rimPoints.length) * 3.0 + phase) * 3.5;
      if (i == 0) {
        subPath.moveTo(p.dx, p.dy + yOff);
      } else {
        subPath.lineTo(p.dx, p.dy + yOff);
      }
    }
    canvas.drawPath(
      subPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = const Color(0xFFD6F1FF).withValues(alpha: 0.60),
    );

    // 3. Floating translucent water splash droplets around bottle sides
    const droplets = [
      (nx: 0.16, dy: -26.0, r: 4.0, sp: 1.0),
      (nx: 0.21, dy: -8.0, r: 2.6, sp: 1.3),
      (nx: 0.27, dy: -36.0, r: 3.2, sp: 0.8),
      (nx: 0.72, dy: -34.0, r: 3.5, sp: 1.1),
      (nx: 0.79, dy: -12.0, r: 2.8, sp: 0.9),
      (nx: 0.85, dy: -28.0, r: 4.2, sp: 1.2),
      (nx: 0.34, dy: 28.0, r: 3.0, sp: 1.4),
      (nx: 0.66, dy: 34.0, r: 3.4, sp: 0.7),
      (nx: 0.50, dy: 44.0, r: 2.5, sp: 1.1),
    ];

    for (final d in droplets) {
      final dx = w * d.nx;
      final dy = waterSurfaceY +
          d.dy +
          math.sin(phase * d.sp + d.nx * 10.0) * 6.0;
      canvas.drawCircle(
        Offset(dx, dy),
        d.r,
        Paint()
          ..color = const Color(0xFFB5E3FF).withValues(alpha: 0.72)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        Offset(dx, dy),
        d.r,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.80)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
      canvas.drawCircle(
        Offset(dx - d.r * 0.28, dy - d.r * 0.28),
        d.r * 0.30,
        Paint()..color = Colors.white.withValues(alpha: 0.95),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FrontWaterWavesPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.waterSurfaceY != waterSurfaceY;
}
