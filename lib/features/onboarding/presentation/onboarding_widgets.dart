import 'package:flutter/material.dart';

/// Shared crisp white & H2O royal-blue visual tokens for onboarding screens.
class OnboardingColors {
  OnboardingColors._();

  static const Color bgBase = Color(0xFFFFFFFF);
  static const Color glowIce = Color(0xFFEFF6FF);
  static const Color glowSky = Color(0xFFDBEAFE);
  static const Color blueStart = Color(0xFF3B82F6);
  static const Color blueMid = Color(0xFF2563EB);
  static const Color blueEnd = Color(0xFF1D4ED8);
  static const Color surfaceSubtle = Color(0xFFF1F5F9);
  static const Color surfaceBorder = Color(0xFFE2E8F0);
  static const Color backButtonFill = Color(0xFFF1F5F9);
  static const Color progressTrack = Color(0xFFE2E8F0);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textInactive = Color(0xFF64748B);
  static const Color tickBright = Color(0xFF475569);
  static const Color tickDim = Color(0xFFCBD5E1);
  static const Color rulerLabel = Color(0xFF475569);

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [blueStart, blueEnd],
  );
}

/// Shared white-canvas layout shell with subtle studio sky glow, back +
/// progress header, title/subtitle, optional unit toggle, body, and blue CTA.
class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({
    super.key,
    required this.progress,
    required this.title,
    required this.subtitle,
    this.unitToggle,
    required this.body,
    required this.onBack,
    required this.onNext,
    this.nextLabel = 'Next',
  });

  final double progress;
  final String title;
  final String subtitle;
  final Widget? unitToggle;
  final Widget body;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final String nextLabel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OnboardingColors.bgBase,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Top-right soft studio sky-blue glow on crisp white background
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.75, -0.82),
                    radius: 1.05,
                    colors: [
                      OnboardingColors.glowSky.withValues(alpha: 0.85),
                      OnboardingColors.glowIce.withValues(alpha: 0.45),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),

                    // Top bar: Back Circle + Progress Track
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          _CircleBackButton(onTap: onBack),
                          const SizedBox(width: 16),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: SizedBox(
                                height: 4,
                                child: Stack(
                                  children: [
                                    const Positioned.fill(
                                      child: ColoredBox(
                                        color: OnboardingColors.progressTrack,
                                      ),
                                    ),
                                    FractionallySizedBox(
                                      widthFactor: progress.clamp(0.0, 1.0),
                                      heightFactor: 1.0,
                                      child: const DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient:
                                              OnboardingColors.accentGradient,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Title & Subtitle
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        children: [
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: OnboardingColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              height: 1.45,
                              color: OnboardingColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (unitToggle != null) ...[
                      const SizedBox(height: 20),
                      Center(child: unitToggle),
                    ],

                    // Main Interactive Picker Area
                    Expanded(child: body),

                    // Bottom Blue Gradient Pill Next Button
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      child: _NextGradientButton(
                        label: nextLabel,
                        onPressed: onNext,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleBackButton extends StatelessWidget {
  const _CircleBackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OnboardingColors.backButtonFill,
      shape: const CircleBorder(
        side: BorderSide(color: OnboardingColors.surfaceBorder),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            Icons.chevron_left_rounded,
            color: OnboardingColors.textPrimary,
            size: 22,
          ),
        ),
      ),
    );
  }
}

/// Pill segmented toggle (`cm` / `ft` or `kg` / `lbs`) with blue active fill.
class UnitTogglePill extends StatelessWidget {
  const UnitTogglePill({
    super.key,
    required this.leftLabel,
    required this.rightLabel,
    required this.isLeftSelected,
    required this.onChanged,
  });

  final String leftLabel;
  final String rightLabel;
  final bool isLeftSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 144,
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: OnboardingColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: OnboardingColors.surfaceBorder),
      ),
      child: Row(
        children: [
          _buildSegment(
            label: leftLabel,
            selected: isLeftSelected,
            onTap: () => onChanged(true),
          ),
          _buildSegment(
            label: rightLabel,
            selected: !isLeftSelected,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }

  Widget _buildSegment({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: selected ? OnboardingColors.accentGradient : null,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? Colors.white : OnboardingColors.textInactive,
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded value display badge used on current weight and target weight screens.
class WeightValueBadge extends StatelessWidget {
  const WeightValueBadge({
    super.key,
    required this.text,
    this.isPrimary = true,
  });

  final String text;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 86,
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: isPrimary ? OnboardingColors.accentGradient : null,
        color: isPrimary ? null : OnboardingColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: isPrimary
            ? null
            : Border.all(color: OnboardingColors.surfaceBorder),
        boxShadow: isPrimary
            ? [
                BoxShadow(
                  color: OnboardingColors.blueMid.withValues(alpha: 0.24),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: isPrimary ? Colors.white : OnboardingColors.textPrimary,
        ),
      ),
    );
  }
}

/// Small upward blue triangle pointer above the horizontal weight ruler.
class UpwardPointerTriangle extends StatelessWidget {
  const UpwardPointerTriangle({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 12,
      height: 9,
      child: CustomPaint(painter: _TrianglePainter()),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  const _TrianglePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = OnboardingColors.blueMid);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NextGradientButton extends StatelessWidget {
  const _NextGradientButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      decoration: BoxDecoration(
        gradient: OnboardingColors.accentGradient,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: OnboardingColors.blueMid.withValues(alpha: 0.26),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
