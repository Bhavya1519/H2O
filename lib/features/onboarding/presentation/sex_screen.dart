import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'onboarding_provider.dart';
import 'onboarding_widgets.dart';

/// Onboarding Step 1: Sex selector (`Male`, `Female`, `Other`) that selects the
/// matching figure shown on the Height screen.
class SexSelectionScreen extends ConsumerWidget {
  const SexSelectionScreen({super.key});

  static const _options = [
    (sex: OnboardingSex.male, icon: Icons.male_rounded),
    (sex: OnboardingSex.female, icon: Icons.female_rounded),
    (sex: OnboardingSex.other, icon: Icons.transgender_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);

    return OnboardingScaffold(
      progress: 0.25,
      title: 'Your Sex',
      subtitle:
          'We use this to personalize your height profile\nand daily hydration plan',
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (int i = 0; i < _options.length; i++) ...[
              _SexOptionButton(
                label: _options[i].sex.label,
                icon: _options[i].icon,
                selected: state.sex == _options[i].sex,
                onTap: () => notifier.setSex(_options[i].sex),
              ),
              if (i < _options.length - 1) const SizedBox(height: 16),
            ],
          ],
        ),
      ),
      onBack: () => context.go('/login'),
      onNext: () => context.go('/onboarding/height'),
    );
  }
}

class _SexOptionButton extends StatelessWidget {
  const _SexOptionButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          gradient: selected ? OnboardingColors.accentGradient : null,
          color: selected ? null : OnboardingColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? OnboardingColors.blueMid
                : OnboardingColors.surfaceBorder,
            width: selected ? 1.5 : 1.0,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: OnboardingColors.blueMid.withValues(alpha: 0.24),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.20)
                    : Colors.white,
                shape: BoxShape.circle,
                border: selected
                    ? null
                    : Border.all(color: OnboardingColors.surfaceBorder),
              ),
              child: Icon(
                icon,
                size: 22,
                color: selected ? Colors.white : OnboardingColors.blueMid,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : OnboardingColors.textPrimary,
                ),
              ),
            ),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? Colors.white : Colors.transparent,
                border: Border.all(
                  color: selected ? Colors.white : OnboardingColors.tickDim,
                  width: 1.8,
                ),
              ),
              child: selected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: OnboardingColors.blueMid,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
