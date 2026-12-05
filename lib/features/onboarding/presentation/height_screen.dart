import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'onboarding_provider.dart';
import 'onboarding_widgets.dart';

/// Onboarding Step 2: Interactive Height selection (`cm` / `ft`) displaying the
/// figure matching the user's selected sex (`Male`, `Female`, or `Other`).
class HeightSelectionScreen extends ConsumerWidget {
  const HeightSelectionScreen({super.key});

  // Feet range: 2 ft (60.96 cm) to 6.5 ft (198.12 cm)
  static const double _minCm = 60.96;
  static const double _maxCm = 198.12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);

    final readoutText = state.useFeet
        ? '${state.feet} ft ${state.inches} in'
        : '${state.heightCm.round()} cm';

    return OnboardingScaffold(
      progress: 0.50,
      title: 'Your Height',
      subtitle:
          'We use your height to personalize your\nfitness and nutrition plan',
      unitToggle: UnitTogglePill(
        leftLabel: 'cm',
        rightLabel: 'ft',
        isLeftSelected: !state.useFeet,
        onChanged: (isCm) => notifier.setUseFeet(!isCm),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 18, 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stageHeight = constraints.maxHeight;
            const rulerWidth = 98.0;
            const topPadding = 34.0;
            const bottomPadding = 14.0;
            final usableHeight =
                (stageHeight - topPadding - bottomPadding).clamp(120.0, 600.0);

            final ratio = ((state.heightCm - _minCm) / (_maxCm - _minCm))
                .clamp(0.0, 1.0);
            final indicatorY = topPadding + usableHeight * (1.0 - ratio);
            final figureHeight =
                (stageHeight - bottomPadding - indicatorY).clamp(64.0, stageHeight);

            void updateFromDy(double localY) {
              final nextRatio =
                  (1.0 - ((localY - topPadding) / usableHeight)).clamp(0.0, 1.0);
              final nextCm = _minCm + nextRatio * (_maxCm - _minCm);
              notifier.setHeightCm(nextCm);
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => updateFromDy(details.localPosition.dy),
              onVerticalDragUpdate: (details) =>
                  updateFromDy(details.localPosition.dy),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Vertical ruler ticks and scale numbers on right
                  Positioned(
                    top: topPadding,
                    bottom: bottomPadding,
                    right: 0,
                    width: rulerWidth,
                    child: CustomPaint(
                      painter: _VerticalHeightRulerPainter(
                        useFeet: state.useFeet,
                        minCm: _minCm,
                        maxCm: _maxCm,
                      ),
                    ),
                  ),

                  // Proportional figure aligned to floor & indicator height
                  Positioned(
                    left: 8,
                    right: rulerWidth + 14,
                    bottom: bottomPadding,
                    height: figureHeight,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: _HeightFigureDisplay(
                        sex: state.sex,
                        height: figureHeight,
                      ),
                    ),
                  ),

                  // Horizontal blue measurement line with readout above left end
                  Positioned(
                    left: 16,
                    right: 4,
                    top: indicatorY - 30,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          readoutText,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: OnboardingColors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: OnboardingColors.blueMid,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 1.5,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      OnboardingColors.blueMid,
                                      OnboardingColors.blueStart
                                          .withValues(alpha: 0.45),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      onBack: () => context.go('/onboarding/sex'),
      onNext: () => context.go('/onboarding/weight'),
    );
  }
}

class _HeightFigureDisplay extends StatelessWidget {
  const _HeightFigureDisplay({
    required this.sex,
    required this.height,
  });

  final OnboardingSex sex;
  final double height;

  @override
  Widget build(BuildContext context) {
    final String? assetPath = switch (sex) {
      OnboardingSex.female => 'assets/images/height_figure_female.png',
      OnboardingSex.male => 'assets/images/height_figure_male.png',
      OnboardingSex.other => null,
    };

    if (assetPath == null) {
      return CustomPaint(
        key: const ValueKey('height_figure_other'),
        size: Size(height * 0.34, height),
        painter: const _NeutralFigurePainter(),
      );
    }

    return Image.asset(
      assetPath,
      key: ValueKey('height_figure_${sex.name}'),
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => CustomPaint(
        size: Size(height * 0.34, height),
        painter: const _NeutralFigurePainter(),
      ),
    );
  }
}

class _VerticalHeightRulerPainter extends CustomPainter {
  const _VerticalHeightRulerPainter({
    required this.useFeet,
    required this.minCm,
    required this.maxCm,
  });

  final bool useFeet;
  final double minCm;
  final double maxCm;

  @override
  void paint(Canvas canvas, Size size) {
    final majorPaint = Paint()
      ..color = OnboardingColors.tickBright
      ..strokeWidth = 1.25;
    final minorPaint = Paint()
      ..color = OnboardingColors.tickDim
      ..strokeWidth = 1.0;

    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    if (useFeet) {
      // Draw ticks per inch from 24 in (2 ft) to 78 in (6.5 ft)
      const minIn = 24;
      const maxIn = 78;
      for (int inch = minIn; inch <= maxIn; inch++) {
        final cm = inch * 2.54;
        final t = ((cm - minCm) / (maxCm - minCm)).clamp(0.0, 1.0);
        final y = size.height * (1.0 - t);
        final isFoot = inch % 12 == 0;
        final isHalfFoot = inch % 6 == 0;

        final tickLen = isFoot ? 46.0 : (isHalfFoot ? 28.0 : 18.0);
        canvas.drawLine(
          Offset(size.width - tickLen, y),
          Offset(size.width, y),
          isFoot ? majorPaint : minorPaint,
        );

        if (isFoot) {
          final ftNum = (inch ~/ 12).toString().padLeft(2, '0');
          textPainter.text = TextSpan(
            text: ftNum,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: OnboardingColors.rulerLabel,
            ),
          );
          textPainter.layout();
          textPainter.paint(
            canvas,
            Offset(0, y - textPainter.height / 2),
          );
        }
      }
    } else {
      // Draw ticks every 2 cm from 62 cm to 198 cm
      for (int cm = 62; cm <= 198; cm += 2) {
        final t = ((cm - minCm) / (maxCm - minCm)).clamp(0.0, 1.0);
        final y = size.height * (1.0 - t);
        final isMajor = cm % 20 == 0;
        final isTen = cm % 10 == 0;

        final tickLen = isMajor ? 46.0 : (isTen ? 28.0 : 16.0);
        canvas.drawLine(
          Offset(size.width - tickLen, y),
          Offset(size.width, y),
          isMajor ? majorPaint : minorPaint,
        );

        if (isMajor) {
          textPainter.text = TextSpan(
            text: '$cm',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: OnboardingColors.rulerLabel,
            ),
          );
          textPainter.layout();
          textPainter.paint(
            canvas,
            Offset(0, y - textPainter.height / 2),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalHeightRulerPainter oldDelegate) {
    return oldDelegate.useFeet != useFeet;
  }
}

/// Clean unisex height silhouette rendered when `Other` is selected (or as fallback).
class _NeutralFigurePainter extends CustomPainter {
  const _NeutralFigurePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF60A5FA),
          Color(0xFF2563EB),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    // Head
    final headR = (h * 0.068).clamp(8.0, w * 0.24);
    canvas.drawCircle(Offset(cx, headR), headR, fillPaint);

    // Neck
    final neckTop = headR * 1.9;
    final torsoTop = h * 0.175;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - w * 0.09, neckTop, cx + w * 0.09, torsoTop + 6),
        const Radius.circular(6),
      ),
      fillPaint,
    );

    // Shoulders & Torso
    final torsoBottom = h * 0.53;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(cx - w * 0.24, torsoTop, cx + w * 0.24, torsoBottom),
        topLeft: Radius.circular(w * 0.12),
        topRight: Radius.circular(w * 0.12),
        bottomLeft: Radius.circular(w * 0.06),
        bottomRight: Radius.circular(w * 0.06),
      ),
      fillPaint,
    );

    // Arms
    final armTop = torsoTop + h * 0.015;
    final armBottom = h * 0.55;
    for (final sign in const [-1.0, 1.0]) {
      final armX = cx + sign * w * 0.31;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(armX - w * 0.055, armTop, armX + w * 0.055, armBottom),
          Radius.circular(w * 0.055),
        ),
        fillPaint,
      );
    }

    // Legs
    final legTop = torsoBottom - 6;
    for (final sign in const [-1.0, 1.0]) {
      final legX = cx + sign * w * 0.125;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(legX - w * 0.08, legTop, legX + w * 0.08, h),
          Radius.circular(w * 0.075),
        ),
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
