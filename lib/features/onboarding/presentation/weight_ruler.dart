import 'package:flutter/material.dart';

import 'onboarding_widgets.dart';

/// Interactive horizontal weight ruler shared by Current Weight and Target
/// Weight onboarding screens, supporting optional range highlighting.
class HorizontalWeightRuler extends StatelessWidget {
  const HorizontalWeightRuler({
    super.key,
    required this.value,
    required this.minValue,
    required this.maxValue,
    required this.onChanged,
    this.highlightFromValue,
    this.majorStep = 20,
    this.minorStep = 2,
  });

  final double value;
  final double minValue;
  final double maxValue;
  final ValueChanged<double> onChanged;
  final double? highlightFromValue;
  final int majorStep;
  final int minorStep;

  static const double _pixelsPerMinorTick = 8.5;

  @override
  Widget build(BuildContext context) {
    final pxPerUnit = _pixelsPerMinorTick / minorStep;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (details) {
        final next = (value - details.delta.dx / pxPerUnit)
            .clamp(minValue, maxValue);
        onChanged(next);
      },
      child: SizedBox(
        height: 112,
        width: double.infinity,
        child: ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0.0, 0.12, 0.88, 1.0],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: CustomPaint(
            painter: _HorizontalRulerPainter(
              value: value,
              minValue: minValue,
              maxValue: maxValue,
              highlightFromValue: highlightFromValue,
              majorStep: majorStep,
              minorStep: minorStep,
              pixelsPerUnit: pxPerUnit,
            ),
          ),
        ),
      ),
    );
  }
}

class _HorizontalRulerPainter extends CustomPainter {
  const _HorizontalRulerPainter({
    required this.value,
    required this.minValue,
    required this.maxValue,
    required this.highlightFromValue,
    required this.majorStep,
    required this.minorStep,
    required this.pixelsPerUnit,
  });

  final double value;
  final double minValue;
  final double maxValue;
  final double? highlightFromValue;
  final int majorStep;
  final int minorStep;
  final double pixelsPerUnit;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    const tickTop = 10.0;
    const tickBottom = 68.0;

    // Optional range highlight band (Target Weight screen: current -> target)
    if (highlightFromValue != null) {
      final startX = centerX + (highlightFromValue! - value) * pixelsPerUnit;
      final endX = centerX;
      final left = startX < endX ? startX : endX;
      final right = startX < endX ? endX : startX;
      if ((right - left).abs() > 1) {
        final bandRect = Rect.fromLTRB(left, tickTop + 4, right, tickBottom - 4);
        final bandPaint = Paint()
          ..shader = LinearGradient(
            begin: startX < endX ? Alignment.centerLeft : Alignment.centerRight,
            end: startX < endX ? Alignment.centerRight : Alignment.centerLeft,
            colors: [
              Colors.transparent,
              OnboardingColors.blueStart.withValues(alpha: 0.24),
            ],
          ).createShader(bandRect);
        canvas.drawRect(bandRect, bandPaint);
      }
    }

    final tickPaint = Paint()..strokeWidth = 1.1;
    final labelPainter = TextPainter(textDirection: TextDirection.ltr);

    final firstTick = (minValue / minorStep).ceil() * minorStep;
    final lastTick = (maxValue / minorStep).floor() * minorStep;

    for (int tick = firstTick; tick <= lastTick; tick += minorStep) {
      final x = centerX + (tick - value) * pixelsPerUnit;
      if (x < -10 || x > size.width + 10) continue;

      final isMajor = tick % majorStep == 0;
      final isCenter = (tick - value).abs() < (minorStep / 2);

      tickPaint.color = isCenter
          ? OnboardingColors.blueMid
          : (isMajor ? OnboardingColors.tickBright : OnboardingColors.tickDim);
      tickPaint.strokeWidth = isCenter ? 1.8 : 1.1;

      final top = isCenter ? tickTop - 2 : (isMajor ? tickTop : tickTop + 4);
      final bottom = isCenter ? tickBottom + 4 : tickBottom;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), tickPaint);

      if (isMajor) {
        labelPainter.text = TextSpan(
          text: '$tick',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: OnboardingColors.rulerLabel,
          ),
        );
        labelPainter.layout();
        labelPainter.paint(
          canvas,
          Offset(x - labelPainter.width / 2, tickBottom + 14),
        );
      }
    }

    // Always draw crisp active indicator line right at center
    canvas.drawLine(
      const Offset(0, tickTop - 2).translate(centerX, 0),
      const Offset(0, tickBottom + 4).translate(centerX, 0),
      Paint()
        ..color = OnboardingColors.blueMid
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _HorizontalRulerPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.highlightFromValue != highlightFromValue ||
        oldDelegate.majorStep != majorStep ||
        oldDelegate.minorStep != minorStep;
  }
}
