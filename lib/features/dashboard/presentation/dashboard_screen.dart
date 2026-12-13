import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/data/auth_service.dart';
import '../../health/data/health_sync_service.dart';
import '../../onboarding/presentation/onboarding_provider.dart';
import '../../water_tracker/presentation/water_provider.dart';
import '../data/hydration_service.dart';
import 'widgets/ios27_liquid_nav_bar.dart';

/// Main H2O dashboard matching the Apple Health iOS 27 light-frost UI:
/// 3 tabs (Hydration, Sharing, Profile), wavy water-filled hero badge,
/// segmented bottle/battery/Bluetooth bento cards, Insights & Hydration Calendar,
/// Plan My Water Intake, Recalibrate Empty Sensor, Firmware Updates, and Share Bottle Data.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  static const Color _bgCanvas = Color(0xFFF2F4F8);
  static const Color _inkPrimary = Color(0xFF0F172A);
  static const Color _inkMuted = Color(0xFF64748B);
  static const Color _appleBlue = Color(0xFF1A84F0);
  static const Color _pillGrey = Color(0xFFF1F4F9);
  static const Color _greenToggle = Color(0xFF22C55E);
  static const Color _roseError = Color(0xFFE11D48);

  final HydrationService _hydrationService = HydrationService();
  final HealthSyncService _healthService = HealthSyncService();
  Timer? _reminderTimer;
  int _tabIndex = 0;
  bool _showingWaterPlan = false;
  bool _editingBodyMetrics = false;
  DateTime _selectedCalendarDay = DateTime.now();
  DateTime _selectedCalendarMonth =
      DateTime(DateTime.now().year, DateTime.now().month);
  bool _healthSyncEnabled = false;
  int _activityMode = 0; // 0: Rest Day, 1: Run, 2: HIIT

  @override
  void initState() {
    super.initState();
    _reminderTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _hydrationService.evaluateReminderTick(),
    );
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    super.dispose();
  }

  String _monthYearLabel(DateTime dt) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[dt.month - 1]} ${dt.year}';
  }

  String _shortMonthDay(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }

  int _signalBarsFromRssi(int? rssi, bool isConnected) {
    if (!isConnected) return 0;
    if (rssi == null) return 3;
    if (rssi >= -60) return 4;
    if (rssi >= -72) return 3;
    if (rssi >= -85) return 2;
    return 1;
  }

  Future<void> _showBottleInfoSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 28,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4D4D8),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'About Bottle Hydration Tracking',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _pillGrey,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _appleBlue,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Your smart bottle measures fluid level via its cap time-of-flight sensor after every sip, logs water temperature, and adjusts your daily target based on your body metrics and activity.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: Color(0xFF52525B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEditNameDialog(String currentName) async {
    final controller = TextEditingController(
      text: currentName == 'H2O User' ? '' : currentName,
    );
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Full Name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Full Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(ctx, text);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated != null && mounted) {
      await AuthService().updateDisplayName(updated);
    }
  }

  void _adjustBodyMetric(
    OnboardingState onboardingState, {
    double dHeight = 0,
    double dWeight = 0,
    double dTarget = 0,
  }) {
    final h = (onboardingState.heightCm + dHeight).clamp(120.0, 230.0);
    final w = (onboardingState.currentWeightKg + dWeight).clamp(30.0, 220.0);
    final d = (onboardingState.targetWeightKg + dTarget).clamp(30.0, 220.0);
    ref.read(onboardingProvider.notifier).updateProfileMetrics(
          heightCm: h,
          currentWeightKg: w,
          targetWeightKg: d,
        );
    final rec = (w * 35).round().clamp(1500, 4500);
    _hydrationService.setTargetGoal(rec);
    ref.read(waterBottleProvider.notifier).setDailyTarget(rec);
  }

  Future<void> _toggleHealthSync(
    bool enable,
    OnboardingState onboardingState,
  ) async {
    if (!enable) {
      _healthService.disconnect();
      setState(() => _healthSyncEnabled = false);
      return;
    }

    final ok = await _healthService.requestAndSync();
    if (!mounted) return;

    setState(() => _healthSyncEnabled = ok);
    if (ok) {
      final w = _healthService.latestWeightKg;
      final h = _healthService.latestHeightCm;
      if (w != null || h != null) {
        ref.read(onboardingProvider.notifier).updateProfileMetrics(
              currentWeightKg: w ?? onboardingState.currentWeightKg,
              heightCm: h ?? onboardingState.heightCm,
            );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _healthService.statusMessage ?? 'Health data synced successfully.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _healthService.statusMessage ??
                'Could not sync Health data on this device.',
          ),
        ),
      );
    }
  }

  Widget _buildWaterPlanPage({
    required OnboardingState onboardingState,
    required int capacityMl,
  }) {
    final healthSynced = _healthService.isConnected;
    final baselineMl =
        (onboardingState.currentWeightKg * 35).round().clamp(1500, 4500);
    final weightBoost =
        onboardingState.targetWeightKg < onboardingState.currentWeightKg
            ? 150
            : 0;
    final int activityBoost;
    if (healthSynced &&
        _healthService.todayActiveKcal != null &&
        _healthService.todayActiveKcal! > 0) {
      activityBoost = (_healthService.todayActiveKcal! * 0.8).round();
    } else if (healthSynced &&
        _healthService.todayWorkoutMinutes != null &&
        _healthService.todayWorkoutMinutes! > 0) {
      activityBoost = _healthService.todayWorkoutMinutes! * 8;
    } else {
      activityBoost =
          _activityMode == 1 ? 360 : (_activityMode == 2 ? 520 : 0);
    }
    final recommendedMl = baselineMl + weightBoost + activityBoost;
    final safeCap = capacityMl > 0 ? capacityMl : 750;
    final refills = (recommendedMl / safeCap).toStringAsFixed(1);

    final hours = _hydrationService.hourlyHistory;
    int morningMl = 0;
    int afternoonMl = 0;
    int eveningMl = 0;
    for (final h in hours) {
      if (h.hour < 12) {
        morningMl += h.amountMl;
      } else if (h.hour < 17) {
        afternoonMl += h.amountMl;
      } else {
        eveningMl += h.amountMl;
      }
    }

    final weightDelta =
        (onboardingState.targetWeightKg - onboardingState.currentWeightKg)
            .round();
    final weightDeltaLabel = weightDelta == 0
        ? 'Maintain target'
        : '${weightDelta > 0 ? '+' : ''}$weightDelta kg goal support';

    final workoutLabel = healthSynced
        ? '${_healthService.todayWorkoutMinutes ?? 0} min'
        : '--';
    final workoutSub = healthSynced
        ? (_healthService.latestWorkoutLabel ?? 'Health Connect')
        : 'Tap Sync Health';
    final energyLabel = healthSynced
        ? '${(_healthService.todayActiveKcal ?? 0).round()} kcal'
        : '--';
    final energySub = healthSynced
        ? '${_healthService.todaySteps ?? 0} steps'
        : 'Not synced';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 108),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GestureDetector(
              onTap: () => setState(() => _showingWaterPlan = false),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chevron_left_rounded,
                      color: _appleBlue,
                      size: 24,
                    ),
                    Text(
                      'Profile',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: _appleBlue,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            GestureDetector(
              onTap: () => _toggleHealthSync(true, onboardingState),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D0F172A),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.favorite_rounded,
                      size: 14,
                      color: _healthSyncEnabled ? _roseError : _inkMuted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _healthSyncEnabled ? 'Sync Health' : 'Local Plan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _healthSyncEnabled ? _roseError : _inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Plan My Water Intake',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: _inkPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Tailored from your activity & body metrics',
          style: TextStyle(fontSize: 13.5, color: _inkMuted),
        ),
        const SizedBox(height: 16),
        _IosCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _pillGrey,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 7,
                            color: _appleBlue,
                          ),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Recommended Today',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _inkMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$refills refills',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _appleBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '$recommendedMl ml',
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                          color: _appleBlue,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$safeCap ml bottle',
                    style: const TextStyle(
                      fontSize: 13,
                      color: _inkMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _ActivityChip(
                      label: 'Rest Day',
                      selected: _activityMode == 0,
                      onTap: () => setState(() => _activityMode = 0),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ActivityChip(
                      label: 'Run · 42m',
                      selected: _activityMode == 1,
                      onTap: () => setState(() => _activityMode = 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ActivityChip(
                      label: 'HIIT · 65m',
                      selected: _activityMode == 2,
                      onTap: () => setState(() => _activityMode = 2),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'FROM BODY & ACTIVITY',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: _inkMuted,
                ),
              ),
              Text(
                healthSynced ? 'Live Synced' : 'Not Synced',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: healthSynced ? _roseError : _inkMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _IosCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Workout',
                      style: TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      workoutLabel,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      workoutSub,
                      style: const TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _IosCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Active Energy',
                      style: TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      energyLabel,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      energySub,
                      style: const TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _IosCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Body Weight',
                      style: TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${onboardingState.currentWeightKg.round()} kg',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Height ${onboardingState.heightCm.round()} cm',
                      style: const TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _IosCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Desired Weight',
                      style: TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${onboardingState.targetWeightKg.round()} kg',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      weightDeltaLabel,
                      style: const TextStyle(fontSize: 12, color: _inkMuted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _IosCard(
          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 12,
          ),
          child: Column(
            children: [
              _BreakdownRow(
                label: 'Body Hydration Baseline',
                value: '$baselineMl ml',
              ),
              const Divider(height: 18, color: Color(0xFFF1F5F9)),
              _BreakdownRow(
                label: 'Weight Goal Boost',
                value: '+$weightBoost ml',
                valueColor: _appleBlue,
              ),
              const Divider(height: 18, color: Color(0xFFF1F5F9)),
              _BreakdownRow(
                label: 'Activity Sweat Loss',
                value: '+$activityBoost ml',
                valueColor: _roseError,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "TODAY'S DRINKING PACE",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: _inkMuted,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PaceBucket(
                      label: 'Morning',
                      value: '$morningMl ml',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PaceBucket(
                      label: 'Afternoon',
                      value: '$afternoonMl ml',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PaceBucket(
                      label: 'Evening',
                      value: '$eveningMl ml',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: ElevatedButton(
            onPressed: () {
              _hydrationService.setTargetGoal(recommendedMl);
              ref
                  .read(waterBottleProvider.notifier)
                  .setDailyTarget(recommendedMl);
              setState(() => _showingWaterPlan = false);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("Today's goal updated to $recommendedMl ml"),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _appleBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              elevation: 0,
            ),
            child: Text(
              "Set $recommendedMl ml as Today's Goal",
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showRecalibrateSheet(WaterBottleState bottleState) async {
    final notifier = ref.read(waterBottleProvider.notifier);
    final isBleConnected = bottleState.isBleConnected;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Recalibrate Empty Sensor',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _inkPrimary,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Done'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _pillGrey,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 70,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _appleBlue, width: 1.5),
                      ),
                      child: const Center(
                        child: Text(
                          '0 ml',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _appleBlue,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Empty Your Bottle',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isBleConnected
                                ? 'Pour out any remaining water and place the bottle upright on a flat table to zero the sensor.'
                                : 'BLE is not connected. Pair your bottle first to zero the load-cell sensor.',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: () async {
                    if (!isBleConnected) {
                      Navigator.pop(ctx);
                      context.go('/ble-scan');
                      return;
                    }
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await notifier.tareScale();
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Sensor tare calibration command sent.'
                              : 'BLE device did not accept calibration command.',
                        ),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _appleBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    isBleConnected ? 'Start Calibration' : 'Pair BLE Bottle',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showFirmwareSheet(WaterBottleState bottleState) async {
    final isBleConnected = bottleState.isBleConnected;
    final fw = bottleState.firmwareVersion ?? _hydrationService.firmwareVersion;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Bottle Firmware Update',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _inkPrimary,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Done'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _pillGrey,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBleConnected
                                ? (bottleState.connectedDeviceName ??
                                    'Smart Bottle')
                                : (_hydrationService.lastPairedDeviceName ??
                                    'Bottle Offline'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isBleConnected
                                ? 'Installed firmware: ${fw ?? "Unknown"}'
                                : (_hydrationService.hasPreviousSync
                                    ? 'Last synced ${_hydrationService.previousSyncAgeLabel()} • Pair bottle to check updates.'
                                    : 'Connect your bottle via BLE to check firmware.'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isBleConnected
                            ? const Color(0xFFE0F2FE)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isBleConnected ? 'Up to date' : 'Standby',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isBleConnected ? _appleBlue : _inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (!isBleConnected) context.go('/ble-scan');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _appleBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    isBleConnected ? 'Close' : 'Pair BLE Bottle',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showLogoutConfirmationSheet(
    String displayName,
    WaterBottleState bottleState,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Log Out of $displayName?',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: _inkPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Your hydration history stays saved locally, and cloud sync will pause until you sign back in.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: _inkMuted),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final notifier = ref.read(waterBottleProvider.notifier);
                    if (bottleState.isBleConnected) {
                      await notifier.disconnectDevice();
                    }
                    await AuthService().signOut();
                    await _hydrationService.loadForUser(null);
                    if (mounted) context.go('/login');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _roseError,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Log Out',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _pillGrey,
                    foregroundColor: _inkPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showShareBottleSheet(WaterBottleState bottleState) async {
    bool nearbyMode = true;
    bool shareIntake = true;
    bool shareNudge = true;
    bool shareRank = true;
    final friendCodeCtrl = TextEditingController();
    final pairCode = bottleState.isBleConnected
        ? (bottleState.connectedDeviceName ?? 'H2O-BLE')
        : 'BLE-NOT-CONNECTED';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(modalCtx).viewInsets.bottom,
          ),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Share Bottle Data',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: _inkPrimary,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(modalCtx),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _pillGrey,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setSheetState(() => nearbyMode = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: nearbyMode
                                    ? Colors.white
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Text(
                                  'Nearby Pair',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        nearbyMode ? _inkPrimary : _inkMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                setSheetState(() => nearbyMode = false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: !nearbyMode
                                    ? Colors.white
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Text(
                                  'Invite & Code',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        !nearbyMode ? _inkPrimary : _inkMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (nearbyMode)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _pillGrey,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.qr_code_2_rounded,
                            size: 48,
                            color: _inkPrimary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Scan or Hold Near Bottle',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: _inkPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Device: $pairCode',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _appleBlue,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _pillGrey,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: friendCodeCtrl,
                              decoration: const InputDecoration(
                                hintText: 'Enter friend bottle code',
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(modalCtx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    friendCodeCtrl.text.trim().isEmpty
                                        ? 'Enter a friend code to connect.'
                                        : 'Connected ${friendCodeCtrl.text.trim()}',
                                  ),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _appleBlue,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            child: const Text('Connect'),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Daily Water Intake (ml)'),
                    value: shareIntake,
                    activeTrackColor: _greenToggle,
                    onChanged: (v) => setSheetState(() => shareIntake = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bottle Vibrate Nudge'),
                    value: shareNudge,
                    activeTrackColor: _greenToggle,
                    onChanged: (v) => setSheetState(() => shareNudge = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Leaderboard Rank'),
                    value: shareRank,
                    activeTrackColor: _greenToggle,
                    onChanged: (v) => setSheetState(() => shareRank = v),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(modalCtx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Share invite ready.'),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _appleBlue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Send Share Invite',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(friendCodeCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final bottleAsync = ref.watch(waterBottleProvider);
    final bottleState = bottleAsync.value ?? const WaterBottleState();
    final onboardingState = ref.watch(onboardingProvider);

    return ListenableBuilder(
      listenable: Listenable.merge(
        [_hydrationService, AuthService.revision, _healthService],
      ),
      builder: (context, _) {
        final targetMl = _hydrationService.isInitialized
            ? _hydrationService.targetGoalMl
            : bottleState.dailyTargetMl;
        final todayMl = _hydrationService.isInitialized
            ? _hydrationService.currentIntakeMl
            : bottleState.todayTotalConsumedMl;
        final progressRatio =
            targetMl > 0 ? (todayMl / targetMl).clamp(0.0, 1.0) : 0.0;

        return Scaffold(
          backgroundColor: _bgCanvas,
          body: SafeArea(
            top: _tabIndex != 0,
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(
                      child: switch (_tabIndex) {
                        0 => _buildHydrationTab(
                            bottleState: bottleState,
                            todayMl: todayMl,
                            goalMl: targetMl,
                            progressRatio: progressRatio,
                          ),
                        1 => _buildSharingTab(
                            bottleState: bottleState,
                            todayMl: todayMl,
                            goalMl: targetMl,
                          ),
                        _ => _showingWaterPlan
                            ? _buildWaterPlanPage(
                                onboardingState: onboardingState,
                                capacityMl: bottleState.totalCapacityMl,
                              )
                            : _buildProfileTab(
                                bottleState: bottleState,
                                onboardingState: onboardingState,
                                goalMl: targetMl,
                              ),
                      },
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 106,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              stops: const [0.0, 0.45, 1.0],
                              colors: [
                                Colors.white.withValues(alpha: 0.85),
                                Colors.white.withValues(alpha: 0.22),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Ios27LiquidNavBar(
                        selectedIndex: _tabIndex,
                        onSelect: (index) => setState(() {
                          _tabIndex = index;
                          _showingWaterPlan = false;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHydrationTab({
    required WaterBottleState bottleState,
    required int todayMl,
    required int goalMl,
    required double progressRatio,
  }) {
    final isBleConnected = bottleState.isBleConnected;
    final capacityMl = bottleState.totalCapacityMl;
    final prevSyncedWaterMl = _hydrationService.previousSyncedWaterMl;
    final prevSyncedBatteryPct = _hydrationService.previousSyncedBatteryPercent;
    final hasPrevSync = !isBleConnected && _hydrationService.hasPreviousSync;
    final prevSyncAge = _hydrationService.previousSyncAgeLabel();

    final inBottleMl = isBleConnected && bottleState.hasLiveReading
        ? bottleState.currentVolumeMl
        : (!isBleConnected ? prevSyncedWaterMl : null);
    final inBottleRatio =
        (inBottleMl != null && capacityMl > 0)
            ? (inBottleMl / capacityMl).clamp(0.0, 1.0)
            : 0.0;
    final hasBattery = isBleConnected && bottleState.hasBatteryReading;
    final isCharging = hasBattery && bottleState.isBatteryCharging;
    final batteryPct = hasBattery
        ? bottleState.batteryPercent
        : (!isBleConnected ? prevSyncedBatteryPct : null);
    final signalBars = _signalBarsFromRssi(bottleState.rssi, isBleConnected);

    final weekly = _hydrationService.last7Days;
    final todayRefills =
        capacityMl > 0 ? (todayMl / capacityMl).floor() : 0;
    final avgRefills = weekly.isEmpty
        ? 0.0
        : weekly
                .map((d) => capacityMl > 0 ? (d.totalMl / capacityMl) : 0.0)
                .reduce((a, b) => a + b) /
            weekly.length;

    final now = DateTime.now();
    final selectedKey = HydrationService.dateKeyFor(_selectedCalendarDay);
    final selectedMatch = weekly.where(
      (d) => HydrationService.dateKeyFor(d.date) == selectedKey,
    );
    final selectedMl = selectedKey == HydrationService.dateKeyFor(now)
        ? todayMl
        : (selectedMatch.isNotEmpty ? selectedMatch.first.totalMl : 0);
    final selectedPct = goalMl > 0 ? ((selectedMl / goalMl) * 100).round() : 0;
    final selectedRefills =
        capacityMl > 0 ? (selectedMl / capacityMl).floor() : 0;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 108),
      children: [
        // 50%-screen dark-blue-to-white top shade with centered intake readout
        Container(
          width: double.infinity,
          height: (MediaQuery.sizeOf(context).height * 0.50).clamp(280.0, 520.0),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.0, 0.35, 0.80, 1.0],
              colors: [
                Color(0xFF0F2B63),
                Color(0xFF93C5FD),
                Colors.white,
                _bgCanvas,
              ],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'About Hydration & Bottle Telemetry',
                        onPressed: _showBottleInfoSheet,
                        icon: Icon(
                          Icons.info_outline_rounded,
                          color: Colors.white.withValues(alpha: 0.92),
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: Semantics(
                        label: '$todayMl ml today',
                        excludeSemantics: true,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$todayMl',
                              style: const TextStyle(
                                fontSize: 60,
                                height: 1.0,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -1.5,
                                color: _inkPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'ml today',
                              style: TextStyle(
                                fontSize: 15.5,
                                height: 1.05,
                                fontWeight: FontWeight.w600,
                                color: _inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // In Bottle Segmented Bar Card
        _IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _pillGrey,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'In Bottle',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _inkMuted,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    inBottleMl != null ? '$inBottleMl' : '--',
                    style: const TextStyle(
                      fontSize: 22,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      color: _inkPrimary,
                    ),
                  ),
                  Text(
                    ' /$capacityMl ml',
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.05,
                      fontWeight: FontWeight.w600,
                      color: _inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SegmentedCapsuleBar(
                count: 22,
                activeCount: (inBottleRatio * 22).round(),
                height: 22,
                activeColor: isBleConnected
                    ? _appleBlue
                    : const Color(0xFF93C5FD),
              ),
              if (!isBleConnected) ...[
                const SizedBox(height: 8),
                Text(
                  hasPrevSync && inBottleMl != null
                      ? 'Last sync • $prevSyncAge'
                      : 'Pair bottle for live fill',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _inkMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Bottle Battery & Bluetooth 2-Column Bento Row
        Row(
          children: [
            Expanded(
              child: _IosCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: isCharging
                                ? _greenToggle
                                : (hasBattery
                                    ? _appleBlue
                                    : const Color(0xFF94A3B8)),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.bolt_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isCharging
                                  ? const Color(0xFFDCFCE7)
                                  : _pillGrey,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isCharging
                                  ? 'Charging'
                                  : (hasBattery
                                      ? '${(batteryPct! * 0.14).round()}d left'
                                      : (batteryPct != null
                                          ? 'Last sync'
                                          : 'Standby')),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isCharging
                                    ? const Color(0xFF15803D)
                                    : _inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Bottle Battery',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.05,
                        color: _inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      batteryPct != null ? '$batteryPct%' : '--%',
                      style: const TextStyle(
                        fontSize: 26,
                        height: 1.05,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (batteryPct != null)
                      _SegmentedCapsuleBar(
                        count: 10,
                        activeCount: ((batteryPct / 100) * 10).round(),
                        height: 9,
                        activeColor: isCharging
                            ? _greenToggle
                            : (hasBattery
                                ? _appleBlue
                                : const Color(0xFF93C5FD)),
                      )
                    else
                      const Text(
                        'Ready to pair',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _inkMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _IosCard(
                onTap: () => context.go('/ble-scan'),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: isBleConnected
                                ? _appleBlue
                                : const Color(0xFF94A3B8),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.bluetooth_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _pillGrey,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isBleConnected
                                  ? _greenToggle
                                  : (hasPrevSync
                                      ? const Color(0xFF60A5FA)
                                      : const Color(0xFF94A3B8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Bluetooth',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.05,
                        color: _inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isBleConnected ? 'Connected' : 'Standby',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isBleConnected ? 19 : 17.5,
                        height: 1.05,
                        fontWeight: FontWeight.w700,
                        color: isBleConnected
                            ? _appleBlue
                            : const Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isBleConnected
                          ? 'Live bottle sync'
                          : (hasPrevSync
                              ? '$prevSyncAge • Tap to pair'
                              : 'Tap to pair'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.05,
                        fontWeight: FontWeight.w600,
                        color: _inkMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: List.generate(4, (idx) {
                        final active = idx < signalBars;
                        return Container(
                          width: 4,
                          height: 4.0 + idx * 2.2,
                          margin: const EdgeInsets.only(right: 3.5),
                          decoration: BoxDecoration(
                            color: active
                                ? _appleBlue
                                : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Insights Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Insights',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: _inkPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                GestureDetector(
                  onTap: () {
                    final prev = DateTime(
                      _selectedCalendarMonth.year,
                      _selectedCalendarMonth.month - 1,
                    );
                    setState(() {
                      _selectedCalendarMonth = prev;
                      _selectedCalendarDay = DateTime(prev.year, prev.month, 1);
                    });
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 20,
                      color: _inkMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  _monthYearLabel(_selectedCalendarMonth),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _inkMuted,
                  ),
                ),
                const SizedBox(width: 2),
                Builder(
                  builder: (_) {
                    final isCurrentMonth =
                        _selectedCalendarMonth.year == now.year &&
                            _selectedCalendarMonth.month == now.month;
                    return GestureDetector(
                      onTap: isCurrentMonth
                          ? null
                          : () {
                              final next = DateTime(
                                _selectedCalendarMonth.year,
                                _selectedCalendarMonth.month + 1,
                              );
                              final isNow = next.year == now.year &&
                                  next.month == now.month;
                              setState(() {
                                _selectedCalendarMonth = next;
                                _selectedCalendarDay = isNow
                                    ? now
                                    : DateTime(next.year, next.month, 1);
                              });
                            },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: isCurrentMonth
                              ? const Color(0xFFCBD5E1)
                              : _inkMuted,
                        ),
                      ),
                    );
                  },
                ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Bottle Refills 7-Day Pace Card
        _IosCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: _appleBlue,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.refresh_rounded,
                            color: Colors.white,
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _pillGrey,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Bottle Refills',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '7-Day Pace',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              avgRefills.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w700,
                                color: _inkPrimary,
                              ),
                            ),
                            const Text(
                              ' / day',
                              style: TextStyle(
                                fontSize: 14,
                                color: _inkMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Today: $todayRefills ${todayRefills == 1 ? "refill" : "refills"} logged',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: weekly.map((day) {
                      const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                      final lbl = labels[(day.date.weekday - 1) % 7];
                      final h = day.totalMl == 0
                          ? 10.0
                          : (day.ratio * 42).clamp(12.0, 42.0);
                      final isToday =
                          HydrationService.dateKeyFor(day.date) ==
                              HydrationService.dateKeyFor(now);
                      return Padding(
                        padding: const EdgeInsets.only(left: 7),
                        child: Column(
                          children: [
                            Container(
                              width: 11,
                              height: h,
                              decoration: BoxDecoration(
                                color: day.totalMl > 0
                                    ? _appleBlue
                                    : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              lbl,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight:
                                    isToday ? FontWeight.w700 : FontWeight.w600,
                                color: isToday ? _appleBlue : _inkMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Hydration Calendar Card
        _IosCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Hydration Calendar',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: _appleBlue,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text(
                    'Goal',
                    style: TextStyle(fontSize: 12, color: _inkMuted),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _appleBlue, width: 1.8),
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Text(
                    'Partial',
                    style: TextStyle(fontSize: 12, color: _inkMuted),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _pillGrey,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_shortMonthDay(_selectedCalendarDay)} \u2022 ${selectedKey == HydrationService.dateKeyFor(now) ? "Today" : "Logged"}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _inkPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$selectedPct% of goal \u2022 $selectedRefills refills',
                            style: const TextStyle(
                              fontSize: 12,
                              color: _inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '$selectedMl ml',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _appleBlue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _buildMonthCalendarGrid(
                now,
                _selectedCalendarMonth,
                goalMl,
                todayMl,
              ),
            ],
          ),
        ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonthCalendarGrid(
    DateTime now,
    DateTime displayMonth,
    int goalMl,
    int todayMl,
  ) {
    final firstDay = DateTime(displayMonth.year, displayMonth.month, 1);
    final daysInMonth =
        DateTime(displayMonth.year, displayMonth.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7; // Sunday = 0
    const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

    final weeklyMap = {
      for (final d in _hydrationService.last7Days)
        HydrationService.dateKeyFor(d.date): d.totalMl,
    };

    return Column(
      children: [
        Row(
          children: weekdays
              .map(
                (w) => Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _inkMuted,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 6,
            crossAxisSpacing: 4,
            childAspectRatio: 1,
          ),
          itemCount: leadingBlanks + daysInMonth,
          itemBuilder: (context, index) {
            if (index < leadingBlanks) return const SizedBox.shrink();
            final dayNum = index - leadingBlanks + 1;
            final date =
                DateTime(displayMonth.year, displayMonth.month, dayNum);
            final key = HydrationService.dateKeyFor(date);
            final isToday = key == HydrationService.dateKeyFor(now);
            final isSelected =
                key == HydrationService.dateKeyFor(_selectedCalendarDay);
            final ml = isToday ? todayMl : (weeklyMap[key] ?? 0);
            final metGoal = goalMl > 0 && ml >= goalMl;
            final partial = ml > 0 && !metGoal;

            return GestureDetector(
              onTap: () => setState(() => _selectedCalendarDay = date),
              child: Center(
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: metGoal ? _appleBlue : Colors.transparent,
                    border: isSelected
                        ? Border.all(color: _appleBlue, width: 2)
                        : (partial
                            ? Border.all(color: _appleBlue, width: 1.6)
                            : null),
                  ),
                  child: Center(
                    child: Text(
                      '$dayNum',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: (metGoal || isToday || isSelected)
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: metGoal
                            ? Colors.white
                            : (date.isAfter(now) ? _inkMuted : _inkPrimary),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSharingTab({
    required WaterBottleState bottleState,
    required int todayMl,
    required int goalMl,
  }) {
    final progress = goalMl > 0 ? (todayMl / goalMl).clamp(0.0, 1.0) : 0.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 108),
      children: [
        const Text(
          'Sharing',
          style: TextStyle(
            fontSize: 28,
            height: 1.05,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: _inkPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Compare daily hydration with friends',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: _inkMuted,
          ),
        ),
        const SizedBox(height: 16),
        _IosCard(
          onTap: () => _showShareBottleSheet(bottleState),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _appleBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.ios_share_rounded,
                  color: _appleBlue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Share Bottle',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Invite friends & sync nudges',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _appleBlue,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Share',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _IosCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Leaderboard',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _inkPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _pillGrey,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Today',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(
                      color: _appleBlue,
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Text(
                        '1',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'You',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _inkPrimary,
                              ),
                            ),
                            Text(
                              '$todayMl ml',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: _appleBlue,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor: const AlwaysStoppedAnimation(_appleBlue),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'No friends paired yet. Tap Share above to invite someone.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _inkMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileTab({
    required WaterBottleState bottleState,
    required OnboardingState onboardingState,
    required int goalMl,
  }) {
    final auth = AuthService();
    final isBleConnected = bottleState.isBleConnected;
    final registeredEmail = (auth.savedEmail != null &&
            auth.savedEmail!.trim().isNotEmpty)
        ? auth.savedEmail!.trim()
        : (onboardingState.ownerEmail != null &&
                onboardingState.ownerEmail!.trim().isNotEmpty
            ? onboardingState.ownerEmail!.trim()
            : 'No email registered');
    final savedName = auth.savedDisplayName;
    final displayName =
        (savedName != null && savedName.trim().isNotEmpty)
            ? savedName.trim()
            : 'H2O User';
    final initials = displayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final fw = bottleState.firmwareVersion ?? _hydrationService.firmwareVersion;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 108),
      children: [
        const Text(
          'Profile',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: _inkPrimary,
          ),
        ),
        const SizedBox(height: 14),

        // User Card: Avatar + Full Name + Registration Email underneath
        _IosCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: _appleBlue,
                child: Text(
                  initials.isNotEmpty ? initials : 'H2',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      registeredEmail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _showEditNameDialog(displayName),
                icon: const Icon(
                  Icons.edit_outlined,
                  color: _appleBlue,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // BODY METRICS
        _IosCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'BODY METRICS',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: _inkMuted,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(
                      () => _editingBodyMetrics = !_editingBodyMetrics,
                    ),
                    child: Text(
                      _editingBodyMetrics ? 'Done' : 'Edit',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _appleBlue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _ProfileMetricCol(
                      label: 'Height',
                      value: '${onboardingState.heightCm.round()}',
                      unit: 'cm',
                      showSteppers: _editingBodyMetrics,
                      onDecrement: () =>
                          _adjustBodyMetric(onboardingState, dHeight: -1),
                      onIncrement: () =>
                          _adjustBodyMetric(onboardingState, dHeight: 1),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: const Color(0xFFE2E8F0),
                  ),
                  Expanded(
                    child: _ProfileMetricCol(
                      label: 'Weight',
                      value: '${onboardingState.currentWeightKg.round()}',
                      unit: 'kg',
                      showSteppers: _editingBodyMetrics,
                      onDecrement: () =>
                          _adjustBodyMetric(onboardingState, dWeight: -1),
                      onIncrement: () =>
                          _adjustBodyMetric(onboardingState, dWeight: 1),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: const Color(0xFFE2E8F0),
                  ),
                  Expanded(
                    child: _ProfileMetricCol(
                      label: 'Target',
                      value: '${onboardingState.targetWeightKg.round()}',
                      unit: 'kg',
                      showSteppers: _editingBodyMetrics,
                      onDecrement: () =>
                          _adjustBodyMetric(onboardingState, dTarget: -1),
                      onIncrement: () =>
                          _adjustBodyMetric(onboardingState, dTarget: 1),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Plan My Water Intake
        _IosCard(
          onTap: () => setState(() => _showingWaterPlan = true),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFE0F2FE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.water_drop_outlined,
                  color: _appleBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Plan My Water Intake',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    Text(
                      'Daily goal \u2022 $goalMl ml target',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                'Plan ›',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _appleBlue,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Apple Health Sync
        _IosCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFFCE7F3),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  color: _roseError,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Health Sync',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    Text(
                      _healthService.isConnected
                          ? (_healthService.statusMessage ??
                              'Synced via Health Connect')
                          : (_healthService.statusMessage ??
                              'Off \u2022 Tap to allow Health Connect'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _healthSyncEnabled,
                activeTrackColor: _greenToggle,
                onChanged: (v) => _toggleHealthSync(v, onboardingState),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Settings Group Card (Allow Notifications, Recalibrate Empty Sensor, Firmware Updates — NO UV-C)
        _IosCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Allow Notifications',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _inkPrimary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Sip reminders & goal alerts',
                          style: TextStyle(fontSize: 12.5, color: _inkMuted),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _hydrationService.remindersEnabled,
                    activeTrackColor: _greenToggle,
                    onChanged: _hydrationService.setRemindersEnabled,
                  ),
                ],
              ),
              const Divider(height: 22, color: Color(0xFFF1F5F9)),
              InkWell(
                onTap: () => _showRecalibrateSheet(bottleState),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Recalibrate Empty Sensor',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _inkPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isBleConnected
                                  ? 'Zero cap sensor over BLE'
                                  : (_hydrationService.hasPreviousSync
                                      ? 'Pair bottle • Last sync ${_hydrationService.previousSyncAgeLabel()}'
                                      : 'Pair bottle over Bluetooth'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Text(
                        'Calibrate ›',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _appleBlue,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 22, color: Color(0xFFF1F5F9)),
              InkWell(
                onTap: () => _showFirmwareSheet(bottleState),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Firmware Updates',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _inkPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isBleConnected
                                  ? 'Current ${fw ?? "Unknown"}'
                                  : (_hydrationService.hasPreviousSync
                                      ? 'Pair bottle • Last sync ${_hydrationService.previousSyncAgeLabel()}'
                                      : 'Pair bottle over Bluetooth'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Update',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _appleBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Log Out Button
        _IosCard(
          onTap: () => _showLogoutConfirmationSheet(displayName, bottleState),
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout_rounded, color: _roseError, size: 20),
              SizedBox(width: 8),
              Text(
                'Log Out',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: _roseError,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _IosCard extends StatelessWidget {
  const _IosCard({
    required this.child,
    required this.padding,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SegmentedCapsuleBar extends StatelessWidget {
  const _SegmentedCapsuleBar({
    required this.count,
    required this.activeCount,
    required this.height,
    this.activeColor = const Color(0xFF1A84F0),
  });

  final int count;
  final int activeCount;
  final double height;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(count, (idx) {
        final active = idx < activeCount;
        return Expanded(
          child: Container(
            height: height,
            margin: EdgeInsets.only(right: idx == count - 1 ? 0 : 4),
            decoration: BoxDecoration(
              color: active ? activeColor : const Color(0xFFE8EDF3),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        );
      }),
    );
  }
}

class _ProfileMetricCol extends StatelessWidget {
  const _ProfileMetricCol({
    required this.label,
    required this.value,
    required this.unit,
    this.showSteppers = false,
    this.onDecrement,
    this.onIncrement,
  });

  final String label;
  final String value;
  final String unit;
  final bool showSteppers;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(width: 2),
            Text(
              unit,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
        if (showSteppers) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _MetricStepButton(
                icon: Icons.remove_rounded,
                onTap: onDecrement,
              ),
              const SizedBox(width: 10),
              _MetricStepButton(
                icon: Icons.add_rounded,
                onTap: onIncrement,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _MetricStepButton extends StatelessWidget {
  const _MetricStepButton({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Icon(
          icon,
          size: 16,
          color: const Color(0xFF0F172A),
        ),
      ),
    );
  }
}

class _ActivityChip extends StatelessWidget {
  const _ActivityChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1A84F0) : const Color(0xFFF1F4F9),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: valueColor ?? const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }
}

class _PaceBucket extends StatelessWidget {
  const _PaceBucket({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1A84F0),
            ),
          ),
        ],
      ),
    );
  }
}
