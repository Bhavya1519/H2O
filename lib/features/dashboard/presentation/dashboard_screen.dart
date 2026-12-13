import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/data/auth_service.dart';
import '../../onboarding/presentation/onboarding_provider.dart';
import '../../water_tracker/presentation/water_provider.dart';
import '../data/hydration_service.dart';
import 'widgets/ios27_liquid_nav_bar.dart';
import 'widgets/wavy_hydration_blob.dart';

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
  Timer? _reminderTimer;
  int _tabIndex = 0;
  DateTime _selectedCalendarDay = DateTime.now();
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

  void _logSip(int amountMl) {
    if (amountMl <= 0) return;
    _hydrationService.logIntake(amountMl, source: 'manual');
    ref.read(waterBottleProvider.notifier).recordManualSip(amountMl);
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

  Future<void> _showQuickLogSheet(
    WaterBottleState bottleState,
    int goalMl,
  ) async {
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
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 28,
              offset: const Offset(0, -4),
            ),
          ],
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
              const Text(
                'Quick Log Intake',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _inkPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isBleConnected
                    ? 'Daily target: $goalMl ml \u2022 Live BLE bottle connected'
                    : 'Daily target: $goalMl ml \u2022 BLE not connected (manual log)',
                style: const TextStyle(fontSize: 12.5, color: _inkMuted),
              ),
              const SizedBox(height: 14),
              Row(
                children: [50, 150, 250, 500].map((ml) {
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: ml == 500 ? 0 : 8),
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _logSip(ml);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _appleBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          '+$ml',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showCustomAmountDialog();
                      },
                      icon: const Icon(Icons.edit_rounded, size: 17),
                      label: const Text('Custom ml'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        context.go('/ble-scan');
                      },
                      icon: const Icon(Icons.bluetooth_rounded, size: 18),
                      label: Text(isBleConnected ? 'Switch BLE' : 'Pair BLE'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCustomAmountDialog() async {
    final controller = TextEditingController();
    final ml = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Custom Amount'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Volume (ml)',
            hintText: 'e.g. 300',
            suffixText: 'ml',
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
              final parsed = int.tryParse(controller.text.trim());
              if (parsed != null && parsed >= 10 && parsed <= 3000) {
                Navigator.pop(ctx, parsed);
              }
            },
            child: const Text('Log'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (ml != null && mounted) {
      _logSip(ml);
    }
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

  Future<void> _showEditMetricsSheet(
    OnboardingState onboardingState,
    int currentGoalMl,
  ) async {
    final heightCtrl = TextEditingController(
      text: onboardingState.heightCm.round().toString(),
    );
    final weightCtrl = TextEditingController(
      text: onboardingState.currentWeightKg.round().toString(),
    );
    final desiredCtrl = TextEditingController(
      text: onboardingState.targetWeightKg.round().toString(),
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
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
                const SizedBox(height: 16),
                const Text(
                  'Edit Body Metrics',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: _inkPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: heightCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Height (cm)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: weightCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Weight (kg)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: desiredCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Desired Weight (kg)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    final h = double.tryParse(heightCtrl.text.trim()) ??
                        onboardingState.heightCm;
                    final w = double.tryParse(weightCtrl.text.trim()) ??
                        onboardingState.currentWeightKg;
                    final d = double.tryParse(desiredCtrl.text.trim()) ??
                        onboardingState.targetWeightKg;
                    ref.read(onboardingProvider.notifier).updateProfileMetrics(
                          heightCm: h,
                          currentWeightKg: w,
                          targetWeightKg: d,
                        );
                    final rec = (w * 35).round().clamp(1500, 4500);
                    _hydrationService.setTargetGoal(rec);
                    ref.read(waterBottleProvider.notifier).setDailyTarget(rec);
                    Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _appleBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Save Metrics',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      heightCtrl.dispose();
      weightCtrl.dispose();
      desiredCtrl.dispose();
    });
  }

  Future<void> _showPlanWaterIntakeSheet(
    OnboardingState onboardingState,
    int capacityMl,
  ) async {
    int localMode = _activityMode;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setSheetState) {
          final baselineMl =
              (onboardingState.currentWeightKg * 35).round().clamp(1500, 4500);
          final weightBoost = onboardingState.targetWeightKg <
                  onboardingState.currentWeightKg
              ? 150
              : 0;
          final activityBoost = localMode == 1 ? 360 : (localMode == 2 ? 520 : 0);
          final recommendedMl = baselineMl + weightBoost + activityBoost;
          final refills = (recommendedMl / (capacityMl > 0 ? capacityMl : 750))
              .toStringAsFixed(1);

          // Real pace from today's logged hourly history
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

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(modalCtx).size.height * 0.88,
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            decoration: const BoxDecoration(
              color: _bgCanvas,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () => Navigator.pop(modalCtx),
                          icon: const Icon(Icons.chevron_left_rounded),
                          label: const Text('Profile'),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.favorite_rounded,
                                size: 14,
                                color: _healthSyncEnabled
                                    ? _roseError
                                    : _inkMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _healthSyncEnabled ? 'Synced' : 'Local Plan',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _inkPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Plan My Water Intake',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tailored from your activity & body metrics',
                      style: TextStyle(fontSize: 13, color: _inkMuted),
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
                                  'Recommended Today',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _inkMuted,
                                  ),
                                ),
                              ),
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
                              Text(
                                '$recommendedMl ml',
                                style: const TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  color: _appleBlue,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '$capacityMl ml bottle',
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
                                  selected: localMode == 0,
                                  onTap: () => setSheetState(() => localMode = 0),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ActivityChip(
                                  label: 'Run',
                                  selected: localMode == 1,
                                  onTap: () => setSheetState(() => localMode = 1),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ActivityChip(
                                  label: 'HIIT',
                                  selected: localMode == 2,
                                  onTap: () => setSheetState(() => localMode = 2),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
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
                          setState(() => _activityMode = localMode);
                          _hydrationService.setTargetGoal(recommendedMl);
                          ref
                              .read(waterBottleProvider.notifier)
                              .setDailyTarget(recommendedMl);
                          Navigator.pop(modalCtx);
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
                ),
              ),
            ),
          );
        },
      ),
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
                                : 'BLE Not Connected',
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
                                : 'Connect your bottle via BLE to check firmware.',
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
                            : const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isBleConnected ? 'Up to date' : 'Offline',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isBleConnected ? _appleBlue : _roseError,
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

  Future<void> _showShareBottleSheet(WaterBottleState bottleState) async {
    bool shareIntake = true;
    bool shareNudge = true;
    bool shareRank = true;
    final pairCode = bottleState.isBleConnected
        ? (bottleState.connectedDeviceName ?? 'H2O-BLE')
        : 'BLE-NOT-CONNECTED';

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setSheetState) => Container(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottleAsync = ref.watch(waterBottleProvider);
    final bottleState = bottleAsync.value ?? const WaterBottleState();
    final onboardingState = ref.watch(onboardingProvider);

    return ListenableBuilder(
      listenable: Listenable.merge([_hydrationService, AuthService.revision]),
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
                        _ => _buildProfileTab(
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
                                const Color(0xFFF4F5F9).withValues(alpha: 0.72),
                                const Color(0xFFF4F5F9).withValues(alpha: 0.16),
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
                        onSelect: (index) => setState(() => _tabIndex = index),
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
    final inBottleMl =
        isBleConnected && bottleState.hasLiveReading
            ? bottleState.currentVolumeMl
            : null;
    final inBottleRatio =
        (inBottleMl != null && capacityMl > 0)
            ? (inBottleMl / capacityMl).clamp(0.0, 1.0)
            : 0.0;
    final hasBattery = isBleConnected && bottleState.hasBatteryReading;
    final batteryPct = hasBattery ? bottleState.batteryPercent : null;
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
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 108),
      children: [
        // Top Info / Quick Log icon
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
<<<<<<< HEAD
            IconButton(
              tooltip: 'Quick log & bottle info',
              onPressed: () => _showQuickLogSheet(bottleState, goalMl),
              icon: const Icon(
                Icons.info_outline_rounded,
                color: _inkMuted,
                size: 24,
=======
            const SizedBox(height: 6),

            // Top Brand Bar ("H₂O / Drink Smart. Live Better." + BLE badge + Settings)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'H\u2082O',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                            letterSpacing: -0.6,
                            color: _navyDark,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Drink Smart. Live Better.',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: _navySubtle,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      if (isLiveConnected) {
                        BottleSettingsSheet.show(context, _hydrationService);
                      } else {
                        context.go('/ble-scan');
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.90),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isLiveConnected
                                  ? const Color(0xFF10B981)
                                  : _blueAccent,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isLiveConnected ? 'ESP32 Live' : 'Pair ESP32',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _navyDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _FrostedCircleIconButton(
                    icon: Icons.settings_outlined,
                    onTap: () =>
                        BottleSettingsSheet.show(context, _hydrationService),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Top Frosted Summary Pill (Droplet | Intake / Target • % | Today v)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: _FrostedGlassCard(
                borderRadius: 30,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF4FB3FF), Color(0xFF0077F5)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.water_drop_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 34,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      color: _navyDark.withValues(alpha: 0.14),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$displayedIntake',
                                style: const TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.6,
                                  color: _navyDark,
                                ),
                              ),
                              const Text(
                                ' ml',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _navyDark,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'of $goalMl ml \u2022 $progressPct%',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: _navySubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _showYesterday = !_showYesterday),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.90),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _showYesterday ? 'Yesterday' : 'Today',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _navyDark,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: _navyDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Live Load-Cell Reading Pill (shows real-time bottle volume/grams)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: GestureDetector(
                onTap: () {
                  if (bottleState.connectionStatus.isConnected) {
                    BottleSettingsSheet.show(context, _hydrationService);
                  } else {
                    context.go('/ble-scan');
                  }
                },
                child: _FrostedGlassCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.sensors_rounded,
                        size: 18,
                        color: isLiveConnected
                            ? const Color(0xFF059669)
                            : _blueAccent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isLiveConnected
                              ? (bottleState.hasLiveReading
                                  ? 'Live Load Cell'
                                  : 'Waiting for Load Cell...')
                              : 'In Bottle (Load Cell)',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _navySubtle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _HomeBatteryBadge(
                        batteryPercent: bottleState.batteryPercent,
                        isLive: isLiveConnected,
                        isCharging: bottleState.isBatteryCharging,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${bottleState.currentVolumeMl} ml • ${bottleState.fillPercentage}%',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _navyDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Open center stage so the floating 4K bottle & waves take spotlight
            const Spacer(),

            // Compact Today's Goal Frosted Card
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: _FrostedGlassCard(
                borderRadius: 24,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 15,
                                  color: _navySubtle,
                                ),
                                SizedBox(width: 7),
                                Text(
                                  "Today's Goal",
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: _navySubtle,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  '$goalMl',
                                  style: const TextStyle(
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    color: _navyDark,
                                  ),
                                ),
                                const Text(
                                  ' ml',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: _navyDark,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: SizedBox(
                                  height: 11,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: ColoredBox(
                                          color: const Color(0xFFBBD9F5)
                                              .withValues(alpha: 0.85),
                                        ),
                                      ),
                                      FractionallySizedBox(
                                        widthFactor:
                                            progressRatio.clamp(0.06, 1.0),
                                        heightFactor: 1.0,
                                        child: const DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.all(
                                              Radius.circular(999),
                                            ),
                                            gradient: LinearGradient(
                                              colors: [
                                                Color(0xFF008CFF),
                                                Color(0xFF006BE6),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '$progressPct%',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: _navyDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Single-line Motivational Tip Pill
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: _FrostedGlassCard(
                borderRadius: 20,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _blueAccent.withValues(alpha: 0.14),
                      ),
                      child: const Icon(
                        Icons.lightbulb_outline_rounded,
                        color: _blueAccent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _tipForProgress(progressPct),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: _navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
>>>>>>> ebc9704cd772e222ce6a762c4bbfc08f23e79861
              ),
            ),
          ],
        ),

        // Wavy Water-Filled Scalloped Hero Badge
        Center(
          child: WavyHydrationBlob(
            intakeMl: todayMl,
            progressRatio: progressRatio,
            onTap: () => _showQuickLogSheet(bottleState, goalMl),
          ),
        ),
        const SizedBox(height: 14),

        // In Bottle Segmented Bar Card
        _IosCard(
          onTap: () => _showQuickLogSheet(bottleState, goalMl),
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
                      fontWeight: FontWeight.w800,
                      color: _inkPrimary,
                    ),
                  ),
                  Text(
                    ' /$capacityMl ml',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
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
              ),
              if (!isBleConnected) ...[
                const SizedBox(height: 8),
                const Text(
                  'BLE not connected',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _roseError,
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
                          decoration: const BoxDecoration(
                            color: _appleBlue,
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
                              color: _pillGrey,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              hasBattery
                                  ? '${(batteryPct! * 0.14).round()}d left'
                                  : 'Offline',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _inkMuted,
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
                        color: _inkMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasBattery ? '$batteryPct%' : '--%',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (hasBattery)
                      _SegmentedCapsuleBar(
                        count: 10,
                        activeCount: ((batteryPct! / 100) * 10).round(),
                        height: 14,
                      )
                    else
                      const Text(
                        'BLE not connected',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _roseError,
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
                              color: isBleConnected ? _greenToggle : _roseError,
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
                        color: _inkMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isBleConnected ? 'Connected' : 'Not Connected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isBleConnected ? 20 : 17,
                        fontWeight: FontWeight.w800,
                        color: isBleConnected ? _appleBlue : _roseError,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isBleConnected ? 'Live bottle sync' : 'Tap to pair',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: _inkMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: List.generate(4, (idx) {
                        final active = idx < signalBars;
                        return Container(
                          width: 6,
                          height: 6.0 + idx * 3.0,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                            color: active
                                ? _appleBlue
                                : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(3),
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
                fontWeight: FontWeight.w800,
                color: _inkPrimary,
              ),
            ),
            Text(
              _monthYearLabel(now),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: _inkMuted,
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
                                fontWeight: FontWeight.w800,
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
<<<<<<< HEAD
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
                                    isToday ? FontWeight.w800 : FontWeight.w600,
                                color: isToday ? _appleBlue : _inkMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
=======
                  Expanded(
                    child: _MetricItem(
                      label: 'Fill',
                      value: '${bottleState.fillPercentage}%',
                    ),
                  ),
                  Expanded(
                    child: _MetricItem(
                      label: 'Last Sip',
                      value: '${bottleState.lastSipAmount} ml',
                    ),
                  ),
                  Expanded(
                    child: _MetricItem(
                      label: bottleState.isBatteryCharging ? 'Charging' : 'Battery',
                      value: (bottleState.isLiveBle &&
                              bottleState.connectionStatus.isConnected)
                          ? '${bottleState.batteryPercent}%'
                          : '--%',
                    ),
>>>>>>> ebc9704cd772e222ce6a762c4bbfc08f23e79861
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
                        fontWeight: FontWeight.w800,
                        color: _appleBlue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _buildMonthCalendarGrid(now, goalMl, todayMl),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonthCalendarGrid(DateTime now, int goalMl, int todayMl) {
    final firstDay = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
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
            final date = DateTime(now.year, now.month, dayNum);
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
            fontWeight: FontWeight.w800,
            color: _inkPrimary,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2896F6), Color(0xFF157BE8)],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.ios_share_rounded,
                  color: Colors.white,
                  size: 22,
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
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Sync intake & nudges',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: () => _showShareBottleSheet(bottleState),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.24),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                child: const Text(
                  'Share ›',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Leaderboard',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _inkPrimary,
              ),
            ),
            Text(
              'Today',
              style: TextStyle(
                fontSize: 13,
                color: _inkMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _IosCard(
          padding: const EdgeInsets.all(16),
          child: Row(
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
                            color: _appleBlue,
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
        ),
        const SizedBox(height: 12),
        _IosCard(
          padding: const EdgeInsets.all(16),
          child: const Text(
            'Tap Share Bottle above to invite friends and compare daily hydration.',
            style: TextStyle(
              fontSize: 13,
              color: _inkMuted,
            ),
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
            fontWeight: FontWeight.w800,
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
                    fontWeight: FontWeight.w800,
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
                    onTap: () =>
                        _showEditMetricsSheet(onboardingState, goalMl),
                    child: const Text(
                      'Edit',
                      style: TextStyle(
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
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: const Color(0xFFE2E8F0),
                  ),
                  Expanded(
                    child: _ProfileMetricCol(
                      label: 'Desired Weight',
                      value: '${onboardingState.targetWeightKg.round()}',
                      unit: 'kg',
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
          onTap: () => _showPlanWaterIntakeSheet(
            onboardingState,
            bottleState.totalCapacityMl,
          ),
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
                      'Apple Health Sync',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    Text(
                      _healthSyncEnabled
                          ? 'Syncing Dietary Water'
                          : 'Off \u2022 Tap to enable',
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
                onChanged: (v) => setState(() => _healthSyncEnabled = v),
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
                                  : 'BLE not connected',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isBleConnected ? _inkMuted : _roseError,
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
                                  : 'BLE not connected',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isBleConnected ? _inkMuted : _roseError,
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
          onTap: () async {
            final notifier = ref.read(waterBottleProvider.notifier);
            if (bottleState.isBleConnected) {
              await notifier.disconnectDevice();
            }
            await AuthService().signOut();
            await _hydrationService.loadForUser(null);
            if (mounted) context.go('/login');
          },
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

<<<<<<< HEAD
class _IosCard extends StatelessWidget {
  const _IosCard({
=======
class _HomeBatteryBadge extends StatelessWidget {
  const _HomeBatteryBadge({
    required this.batteryPercent,
    required this.isLive,
    this.isCharging = false,
  });

  final int batteryPercent;
  final bool isLive;
  final bool isCharging;

  @override
  Widget build(BuildContext context) {
    final pct = batteryPercent.clamp(0, 100);
    final Color tone;
    final IconData icon;
    if (!isLive) {
      tone = const Color(0xFF64748B);
      icon = Icons.battery_unknown_rounded;
    } else if (isCharging) {
      tone = const Color(0xFF0284C7);
      icon = Icons.battery_charging_full_rounded;
    } else if (pct >= 50) {
      tone = const Color(0xFF059669);
      icon = pct >= 85 ? Icons.battery_full_rounded : Icons.battery_5_bar_rounded;
    } else if (pct >= 20) {
      tone = const Color(0xFFD97706);
      icon = Icons.battery_3_bar_rounded;
    } else {
      tone = const Color(0xFFE11D48);
      icon = Icons.battery_alert_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: tone),
          const SizedBox(width: 3),
          Text(
            isLive ? '$pct%' : '--%',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: tone,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricItem extends StatelessWidget {
  const _MetricItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF4C6891)),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0B1B48),
            ),
          ),
        ),
      ],
    );
  }
}

class _FrostedCircleIconButton extends StatelessWidget {
  const _FrostedCircleIconButton({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Material(
          color: Colors.white.withValues(alpha: 0.62),
          shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.88)),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 42,
              height: 42,
              child: Icon(icon, color: const Color(0xFF0B1B48), size: 22),
            ),
          ),
        ),
      ),
    );
  }
}

class _FrostedGlassCard extends StatelessWidget {
  const _FrostedGlassCard({
>>>>>>> ebc9704cd772e222ce6a762c4bbfc08f23e79861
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
  });

  final int count;
  final int activeCount;
  final double height;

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
              color: active
                  ? const Color(0xFF1A84F0)
                  : const Color(0xFFE8EDF3),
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
  });

  final String label;
  final String value;
  final String unit;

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
                fontWeight: FontWeight.w800,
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
      ],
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
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Color(0xFF0F172A),
          ),
        ),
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
              fontWeight: FontWeight.w800,
              color: Color(0xFF1A84F0),
            ),
          ),
        ],
      ),
    );
  }
}
