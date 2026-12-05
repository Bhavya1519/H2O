import 'package:flutter_riverpod/flutter_riverpod.dart';

/// User sex selection captured at the start of onboarding.
enum OnboardingSex {
  male('Male'),
  female('Female'),
  other('Other');

  const OnboardingSex(this.label);

  final String label;
}

/// Holds user body metrics collected during the 4-step onboarding flow.
class OnboardingState {
  const OnboardingState({
    this.sex = OnboardingSex.female,
    this.heightCm = 157.5, // ~5 ft 2 in
    this.useFeet = true,
    this.currentWeightKg = 60.0,
    this.targetWeightKg = 80.0,
    this.useLbs = false,
    this.hasCompleted = false,
  });

  final OnboardingSex sex;
  final double heightCm;
  final bool useFeet;
  final double currentWeightKg;
  final double targetWeightKg;
  final bool useLbs;
  final bool hasCompleted;

  /// Recommended daily hydration target in mL (~35 mL per kg).
  int get recommendedDailyGoalMl =>
      (currentWeightKg * 35).round().clamp(1500, 4500);

  int get totalInches => (heightCm / 2.54).round().clamp(24, 83);
  int get feet => totalInches ~/ 12;
  int get inches => totalInches % 12;

  int get displayCurrentWeight => useLbs
      ? (currentWeightKg * 2.20462).round()
      : currentWeightKg.round();

  int get displayTargetWeight => useLbs
      ? (targetWeightKg * 2.20462).round()
      : targetWeightKg.round();

  OnboardingState copyWith({
    OnboardingSex? sex,
    double? heightCm,
    bool? useFeet,
    double? currentWeightKg,
    double? targetWeightKg,
    bool? useLbs,
    bool? hasCompleted,
  }) {
    return OnboardingState(
      sex: sex ?? this.sex,
      heightCm: heightCm ?? this.heightCm,
      useFeet: useFeet ?? this.useFeet,
      currentWeightKg: currentWeightKg ?? this.currentWeightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      useLbs: useLbs ?? this.useLbs,
      hasCompleted: hasCompleted ?? this.hasCompleted,
    );
  }
}

class OnboardingNotifier extends Notifier<OnboardingState> {
  @override
  OnboardingState build() => const OnboardingState();

  void setSex(OnboardingSex sex) {
    state = state.copyWith(sex: sex);
  }

  void setHeightCm(double cm) {
    state = state.copyWith(heightCm: cm.clamp(60.0, 210.0));
  }

  void setUseFeet(bool useFeet) {
    state = state.copyWith(useFeet: useFeet);
  }

  void setCurrentWeightKg(double kg) {
    state = state.copyWith(currentWeightKg: kg.clamp(20.0, 180.0));
  }

  void setTargetWeightKg(double kg) {
    state = state.copyWith(targetWeightKg: kg.clamp(20.0, 180.0));
  }

  void setUseLbs(bool useLbs) {
    state = state.copyWith(useLbs: useLbs);
  }

  void markCompleted() {
    state = state.copyWith(hasCompleted: true);
  }
}

final onboardingProvider =
    NotifierProvider<OnboardingNotifier, OnboardingState>(
  OnboardingNotifier.new,
);
