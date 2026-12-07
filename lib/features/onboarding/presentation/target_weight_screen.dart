import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/data/auth_service.dart';
import '../../dashboard/data/hydration_service.dart';
import '../../water_tracker/presentation/water_provider.dart';
import 'onboarding_provider.dart';
import 'onboarding_widgets.dart';
import 'weight_ruler.dart';

/// Onboarding Step 3: Target Weight selector (`kg` / `lbs`) showing current vs
/// target badges and a highlighted delta range band across the ruler.
class TargetWeightScreen extends ConsumerWidget {
  const TargetWeightScreen({super.key});

  static const double _minKg = 20.0;
  static const double _maxKg = 160.0;
  static const double _kgToLbs = 2.20462;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);

    final currentDisplay = state.useLbs
        ? state.currentWeightKg * _kgToLbs
        : state.currentWeightKg;
    final targetDisplay = state.useLbs
        ? state.targetWeightKg * _kgToLbs
        : state.targetWeightKg;

    return OnboardingScaffold(
      progress: 1.0,
      title: 'Your Target weight',
      subtitle:
          'Set a target weight to personalize your health\nand progress journey.',
      unitToggle: UnitTogglePill(
        leftLabel: 'kg',
        rightLabel: 'lbs',
        isLeftSelected: !state.useLbs,
        onChanged: (isKg) => notifier.setUseLbs(!isKg),
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              WeightValueBadge(
                text: '${currentDisplay.round()}',
                isPrimary: true,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: OnboardingColors.textPrimary,
                  size: 22,
                ),
              ),
              WeightValueBadge(
                text: '${targetDisplay.round()}',
                isPrimary: false,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const UpwardPointerTriangle(),
          const SizedBox(height: 10),
          HorizontalWeightRuler(
            value: targetDisplay,
            highlightFromValue: currentDisplay,
            minValue: state.useLbs ? _minKg * _kgToLbs : _minKg,
            maxValue: state.useLbs ? _maxKg * _kgToLbs : _maxKg,
            majorStep: state.useLbs ? 40 : 20,
            minorStep: state.useLbs ? 4 : 2,
            onChanged: (nextDisplay) {
              final nextKg =
                  state.useLbs ? nextDisplay / _kgToLbs : nextDisplay;
              notifier.setTargetWeightKg(nextKg);
            },
          ),
        ],
      ),
      onBack: () => context.go('/onboarding/weight'),
      onNext: () {
        final goalMl = state.recommendedDailyGoalMl;
        HydrationService().setTargetGoal(goalMl);
        ref.read(waterBottleProvider.notifier).setDailyTarget(goalMl);
        notifier.markCompleted(ownerEmail: AuthService().savedEmail);
        context.go('/ble-scan');
      },
    );
  }
}
