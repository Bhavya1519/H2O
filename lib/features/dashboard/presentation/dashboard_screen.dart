import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_service.dart';
import '../../onboarding/presentation/onboarding_provider.dart';
import '../../water_tracker/presentation/water_provider.dart';
import '../data/hydration_service.dart';
import 'widgets/bottle_settings_sheet.dart';
import 'widgets/hourly_intake_chart.dart';
import 'widgets/ios27_liquid_nav_bar.dart';
import 'widgets/water_bottle_stage.dart';

/// Main hydrated Home & dashboard shell featuring the user's paired 4K smart
/// bottle floating in live animated water waves and an iOS 27 Liquid Glass dock.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  static const Color _navyDark = Color(0xFF0B1B48);
  static const Color _navySubtle = Color(0xFF33507A);
  static const Color _blueAccent = Color(0xFF0080FF);

  final HydrationService _hydrationService = HydrationService();
  int _tabIndex = 0;
  bool _showYesterday = false;

  void _logSipFromBottle(WaterBottleState bottleState) {
    if (bottleState.isLiveBle && bottleState.connectionStatus.isConnected) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Live ESP32 sensor active — weight and sips update automatically.',
          ),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    ref.read(waterBottleProvider.notifier).recordManualSip(50);
    _hydrationService.logIntake(50);
  }

  String _tipForProgress(int pct) {
    if (pct >= 100) return 'Daily hydration goal reached! Great job!';
    if (pct >= 50) return "Great! Keep going, you're on track!";
    if (pct > 0) return 'Good start! Tap your bottle anytime to log a sip.';
    return 'Tap your bottle to log your first 50 ml sip.';
  }

  @override
  Widget build(BuildContext context) {
    final bottleAsync = ref.watch(waterBottleProvider);
    final bottleState = bottleAsync.value ?? const WaterBottleState();
    final onboardingState = ref.watch(onboardingProvider);

    return ListenableBuilder(
      listenable: _hydrationService,
      builder: (context, _) {
        final targetMl = bottleState.dailyTargetMl > 0
            ? bottleState.dailyTargetMl
            : _hydrationService.targetGoalMl;
        final rawTodayMl = bottleState.todayTotalConsumedMl;
        final displayedIntake = _showYesterday
            ? (targetMl * 0.85).round()
            : rawTodayMl;
        final progressRatio =
            targetMl > 0 ? (displayedIntake / targetMl).clamp(0.0, 1.0) : 0.0;
        final progressPct = (progressRatio * 100).round();

        return Scaffold(
          backgroundColor: const Color(0xFFE6F3FE),
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Crisp sky-white -> ocean-blue canvas matching liquid aesthetic
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFF3F8FF),
                      Color(0xFFDDF0FE),
                      Color(0xFFAAD8FA),
                      Color(0xFF83C6F8),
                    ],
                    stops: [0.0, 0.34, 0.68, 1.0],
                  ),
                ),
              ),

              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: switch (_tabIndex) {
                            0 => _buildHomeTab(
                                bottleState: bottleState,
                                displayedIntake: displayedIntake,
                                goalMl: targetMl,
                                progressRatio: progressRatio,
                                progressPct: progressPct,
                              ),
                            1 => _buildStatsTab(
                                bottleState: bottleState,
                                displayedIntake: displayedIntake,
                                goalMl: targetMl,
                              ),
                            2 => _buildRemindersTab(),
                            _ => _buildProfileTab(
                                onboardingState: onboardingState,
                                goalMl: targetMl,
                              ),
                          },
                        ),
                        Ios27LiquidNavBar(
                          selectedIndex: _tabIndex,
                          onSelect: (index) =>
                              setState(() => _tabIndex = index),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHomeTab({
    required WaterBottleState bottleState,
    required int displayedIntake,
    required int goalMl,
    required double progressRatio,
    required int progressPct,
  }) {
    final isLiveConnected =
        bottleState.isLiveBle && bottleState.connectionStatus.isConnected;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Center-to-bottom floating bottle + waves spanning seamlessly behind cards
        Positioned.fill(
          top: 90,
          child: WaterBottleStage(
            key: ValueKey(_hydrationService.homeBottleAsset),
            bottleAssetPath: _hydrationService.homeBottleAsset,
            fillRatio: bottleState.fillRatio,
            onBottleTap: () => _logSipFromBottle(bottleState),
          ),
        ),

        // 2. Minimal foreground HUD elements floating above water
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatsTab({
    required WaterBottleState bottleState,
    required int displayedIntake,
    required int goalMl,
  }) {
    final remaining = (goalMl - displayedIntake).clamp(0, goalMl);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      children: [
        const Text(
          'Hydration Stats',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _navyDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${bottleState.connectedDeviceName ?? _hydrationService.connectedDeviceName} telemetry summary',
          style: const TextStyle(fontSize: 13, color: _navySubtle),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _FrostedGlassCard(
                borderRadius: 20,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ACTIVE STREAK',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: _navySubtle,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_hydrationService.streakDays} Days',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _navyDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FrostedGlassCard(
                borderRadius: 20,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'REMAINING',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: _navySubtle,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$remaining ml',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _navyDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _FrostedGlassCard(
          borderRadius: 20,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'LIVE LOAD-CELL SENSOR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: _navySubtle,
                    ),
                  ),
                  Text(
                    bottleState.formattedLastReadingTime,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _blueAccent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricItem(
                      label: 'In Bottle',
                      value: '${bottleState.currentVolumeMl} ml',
                    ),
                  ),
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
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        HourlyIntakeChart(history: _hydrationService.hourlyHistory),
      ],
    );
  }

  Widget _buildRemindersTab() {
    const intervals = [30, 45, 60, 90];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      children: [
        const Text(
          'Smart Reminders',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _navyDark,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Bottle halo pulse and gentle hydration nudges',
          style: TextStyle(fontSize: 13, color: _navySubtle),
        ),
        const SizedBox(height: 18),
        _FrostedGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hydration Alerts',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _navyDark,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Glow bottle cap when inactive',
                      style: TextStyle(fontSize: 12.5, color: _navySubtle),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _hydrationService.remindersEnabled,
                activeThumbColor: Colors.white,
                activeTrackColor: _blueAccent,
                onChanged: _hydrationService.setRemindersEnabled,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _FrostedGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Reminder Frequency',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _navyDark,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: intervals.map((min) {
                  final selected =
                      _hydrationService.reminderIntervalMinutes == min;
                  return ChoiceChip(
                    label: Text('$min min'),
                    selected: selected,
                    selectedColor: _blueAccent,
                    backgroundColor: Colors.white.withValues(alpha: 0.7),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : _navyDark,
                    ),
                    onSelected: (_) =>
                        _hydrationService.setReminderInterval(min),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileTab({
    required OnboardingState onboardingState,
    required int goalMl,
  }) {
    final auth = AuthService();
    final savedName = auth.savedDisplayName;
    final displayName =
        (savedName != null && savedName.trim().isNotEmpty)
            ? savedName
            : 'H2O Member';
    final email = auth.savedEmail ?? 'Signed in locally';

    const finishOptions = [
      (
        label: 'Pearl Gold',
        asset: 'assets/images/home_bottle_pearl_gold.png',
        name: 'H2O Pearl Gold 750ml',
      ),
      (
        label: 'Sky Alpine',
        asset: 'assets/images/home_bottle_sky_alpine.png',
        name: 'H2O Sky Alpine 750ml',
      ),
      (
        label: 'Midnight',
        asset: 'assets/images/home_bottle_navy_alpine.png',
        name: 'H2O Midnight Alpine 750ml',
      ),
      (
        label: 'Matte Onyx',
        asset: 'assets/images/home_bottle_obsidian.png',
        name: 'H2O Matte Onyx 750ml',
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      children: [
        const Text(
          'Profile & Bottle',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _navyDark,
          ),
        ),
        const SizedBox(height: 16),
        _FrostedGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: _blueAccent.withValues(alpha: 0.16),
                child: const Icon(
                  Icons.person_rounded,
                  color: _blueAccent,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      email,
                      style: const TextStyle(fontSize: 12.5, color: _navySubtle),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _FrostedGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Body Metrics',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _navyDark,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricItem(
                      label: 'Sex',
                      value: onboardingState.sex.label,
                    ),
                  ),
                  Expanded(
                    child: _MetricItem(
                      label: 'Height',
                      value: onboardingState.useFeet
                          ? '${onboardingState.feet}ft ${onboardingState.inches}in'
                          : '${onboardingState.heightCm.round()} cm',
                    ),
                  ),
                  Expanded(
                    child: _MetricItem(
                      label: 'Weight',
                      value: '${onboardingState.currentWeightKg.round()} kg',
                    ),
                  ),
                  Expanded(
                    child: _MetricItem(label: 'Goal', value: '$goalMl ml'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _FrostedGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Active Bottle',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _navyDark,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go('/ble-scan'),
                    style: TextButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                    child: const Text('Pair New Bottle'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: finishOptions.map((item) {
                  final selected =
                      _hydrationService.homeBottleAsset == item.asset;
                  return ChoiceChip(
                    label: Text(item.label),
                    selected: selected,
                    selectedColor: _blueAccent,
                    backgroundColor: Colors.white.withValues(alpha: 0.7),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : _navyDark,
                    ),
                    onSelected: (_) => _hydrationService.updateTelemetry(
                      deviceName: item.name,
                      homeBottleAsset: item.asset,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            onPressed: () async {
              await AuthService().signOut();
              if (mounted) context.go('/login');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.85),
              foregroundColor: AppColors.roseError,
              elevation: 0,
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.logout_rounded, size: 19),
            label: const Text(
              'Sign Out',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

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
    required this.child,
    required this.borderRadius,
    required this.padding,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F3D7A).withValues(alpha: 0.08),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: 0.72),
                  const Color(0xFFEAF4FF).withValues(alpha: 0.56),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 1.2,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
