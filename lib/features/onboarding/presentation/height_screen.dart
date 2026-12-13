import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

            void updateFromDy(double localY) {
              final nextRatio =
                  (1.0 - ((localY - topPadding) / usableHeight)).clamp(0.0, 1.0);
              final nextCm = _minCm + nextRatio * (_maxCm - _minCm);
              if (nextCm.round() != state.heightCm.round()) {
                HapticFeedback.selectionClick();
              }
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
