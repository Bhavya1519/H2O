import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    this.ownerEmail,
  });

  static const String _sexKey = 'h2o_ob_sex';
  static const String _heightKey = 'h2o_ob_height_cm';
  static const String _useFeetKey = 'h2o_ob_use_feet';
  static const String _weightKey = 'h2o_ob_weight_kg';
  static const String _targetWeightKey = 'h2o_ob_target_kg';
  static const String _useLbsKey = 'h2o_ob_use_lbs';
  static const String _completedKey = 'h2o_ob_completed';
  static const String _ownerEmailKey = 'h2o_ob_owner_email';

  final OnboardingSex sex;
  final double heightCm;
  final bool useFeet;
  final double currentWeightKg;
  final double targetWeightKg;
  final bool useLbs;
  final bool hasCompleted;
  final String? ownerEmail;

  /// Loads previously saved onboarding metrics & completion flag from disk.
  static Future<OnboardingState> loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sexIdx = prefs.getInt(_sexKey);
      final sex = (sexIdx != null &&
              sexIdx >= 0 &&
              sexIdx < OnboardingSex.values.length)
          ? OnboardingSex.values[sexIdx]
          : OnboardingSex.female;
      return OnboardingState(
        sex: sex,
        heightCm: prefs.getDouble(_heightKey) ?? 157.5,
        useFeet: prefs.getBool(_useFeetKey) ?? true,
        currentWeightKg: prefs.getDouble(_weightKey) ?? 60.0,
        targetWeightKg: prefs.getDouble(_targetWeightKey) ?? 80.0,
        useLbs: prefs.getBool(_useLbsKey) ?? false,
        hasCompleted: prefs.getBool(_completedKey) ?? false,
        ownerEmail: prefs.getString(_ownerEmailKey),
      );
    } catch (_) {
      return const OnboardingState();
    }
  }

  /// Persists this onboarding snapshot to [SharedPreferences].
  Future<void> saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_sexKey, sex.index);
      await prefs.setDouble(_heightKey, heightCm);
      await prefs.setBool(_useFeetKey, useFeet);
      await prefs.setDouble(_weightKey, currentWeightKg);
      await prefs.setDouble(_targetWeightKey, targetWeightKg);
      await prefs.setBool(_useLbsKey, useLbs);
      await prefs.setBool(_completedKey, hasCompleted);
      if (ownerEmail != null && ownerEmail!.isNotEmpty) {
        await prefs.setString(_ownerEmailKey, ownerEmail!);
      }
    } catch (_) {}
  }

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
    String? ownerEmail,
  }) {
    return OnboardingState(
      sex: sex ?? this.sex,
      heightCm: heightCm ?? this.heightCm,
      useFeet: useFeet ?? this.useFeet,
      currentWeightKg: currentWeightKg ?? this.currentWeightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      useLbs: useLbs ?? this.useLbs,
      hasCompleted: hasCompleted ?? this.hasCompleted,
      ownerEmail: ownerEmail ?? this.ownerEmail,
    );
  }
}

class OnboardingNotifier extends Notifier<OnboardingState> {
  OnboardingNotifier([this._initialState]);

  final OnboardingState? _initialState;

  @override
  OnboardingState build() => _initialState ?? const OnboardingState();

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

  void setOwnerEmail(String? ownerEmail) {
    final clean = ownerEmail?.trim().toLowerCase();
    if (clean == null || clean.isEmpty) return;
    state = state.copyWith(ownerEmail: clean);
    state.saveToPrefs();
  }

  void updateProfileMetrics({
    OnboardingSex? sex,
    double? heightCm,
    double? currentWeightKg,
    double? targetWeightKg,
    bool? useFeet,
    bool? useLbs,
  }) {
    state = state.copyWith(
      sex: sex,
      heightCm: heightCm?.clamp(60.0, 210.0),
      currentWeightKg: currentWeightKg?.clamp(20.0, 180.0),
      targetWeightKg: targetWeightKg?.clamp(20.0, 180.0),
      useFeet: useFeet,
      useLbs: useLbs,
    );
    state.saveToPrefs();
  }

  void markCompleted({String? ownerEmail}) {
    state = state.copyWith(
      hasCompleted: true,
      ownerEmail: ownerEmail?.trim().toLowerCase(),
    );
    state.saveToPrefs();
  }
}

final onboardingProvider =
    NotifierProvider<OnboardingNotifier, OnboardingState>(
  OnboardingNotifier.new,
);
