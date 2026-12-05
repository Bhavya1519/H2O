import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'onboarding_provider.dart';
import 'onboarding_widgets.dart';
import 'weight_ruler.dart';

/// Onboarding Step 2: Current Weight selector (`kg` / `lbs`) with centered
/// lime-to-mint value pill, pointer triangle, and scrollable weight ruler.
class CurrentWeightScreen extends ConsumerWidget {
  const CurrentWeightScreen({super.key});

  static const double _minKg = 20.0;
  static const double _maxKg = 160.0;
  static const double _kgToLbs = 2.20462;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);

    final displayVal = state.useLbs
        ? state.currentWeightKg * _kgToLbs
        : state.currentWeightKg;

    return OnboardingScaffold(
      progress: 0.75,
      title: 'Your current weight',
      subtitle:
          'Enter your weight to set a baseline for personalized\ngoals and progress tracking',
      unitToggle: UnitTogglePill(
        leftLabel: 'kg',
        rightLabel: 'lbs',
        isLeftSelected: !state.useLbs,
        onChanged: (isKg) => notifier.setUseLbs(!isKg),
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          WeightValueBadge(
            text: '${displayVal.round()}',
            isPrimary: true,
          ),
          const SizedBox(height: 16),
          const UpwardPointerTriangle(),
          const SizedBox(height: 10),
          HorizontalWeightRuler(
            value: displayVal,
            minValue: state.useLbs ? _minKg * _kgToLbs : _minKg,
            maxValue: state.useLbs ? _maxKg * _kgToLbs : _maxKg,
            majorStep: state.useLbs ? 40 : 20,
            minorStep: state.useLbs ? 4 : 2,
            onChanged: (nextDisplay) {
              final nextKg =
                  state.useLbs ? nextDisplay / _kgToLbs : nextDisplay;
              notifier.setCurrentWeightKg(nextKg);
            },
          ),
        ],
      ),
      onBack: () => context.go('/onboarding/height'),
      onNext: () => context.go('/onboarding/target-weight'),
    );
  }
}
