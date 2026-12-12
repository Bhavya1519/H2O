import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../water_tracker/presentation/water_provider.dart';
import '../../data/hydration_service.dart';

/// Modal bottom sheet displaying H2O IoT bottle hardware diagnostics, live load-cell
/// readings, calibration controls, UV-C cleaning, and settings.
class BottleSettingsSheet extends ConsumerWidget {
  final HydrationService service;

  const BottleSettingsSheet({
    super.key,
    required this.service,
  });

  static Future<void> show(BuildContext context, HydrationService service) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => BottleSettingsSheet(service: service),
    );
  }

  Future<void> _runScaleCommand(
    BuildContext context,
    Future<bool> Function() action,
    String successMessage,
  ) async {
    final ok = await action();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? successMessage
              : 'Could not send command. Check ESP32 BLE connection.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _showCalibrateDialog(
    BuildContext context,
    WaterBottleNotifier notifier,
  ) async {
    final controller = TextEditingController(text: '500');
    final grams = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Calibrate Load Cell'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '1. First make sure you tapped Tare Zero with nothing on the scale.\n'
              '2. Place a known reference weight on the load cell and enter its grams:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Known weight (grams)',
                suffixText: 'g',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final val = double.tryParse(controller.text.trim());
              if (val != null && val > 0) {
                Navigator.pop(ctx, val);
              }
            },
            child: const Text('Calibrate'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (grams != null && context.mounted) {
      await _runScaleCommand(
        context,
        () => notifier.calibrateReferenceWeight(grams),
        'Sent calibration command for ${grams.toStringAsFixed(0)} g.',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bottleState =
        ref.watch(waterBottleProvider).value ?? const WaterBottleState();
    final notifier = ref.read(waterBottleProvider.notifier);
    final isLiveConnected =
        bottleState.isLiveBle && bottleState.connectionStatus.isConnected;
    final isAnyConnected = isLiveConnected || service.isConnected;
    final statusLabel = isLiveConnected
        ? 'LIVE BLE'
        : (service.isConnected ? 'CONNECTED' : 'DISCONNECTED');

    return ListenableBuilder(
      listenable: service,
      builder: (context, child) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          padding: EdgeInsets.only(
            top: 16,
            left: 20,
            right: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: AppColors.glassBorder,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 40,
                offset: const Offset(0, -10),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Sheet Grab Handle
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Title and Connection Status
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'HARDWARE TELEMETRY',
                            style: AppTypography.metricCaption.copyWith(
                              color: AppColors.textCyanHighlight,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            bottleState.connectedDeviceName ??
                                service.connectedDeviceName,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.headlineSmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isAnyConnected
                            ? AppColors.emeraldAccent.withValues(alpha: 0.15)
                            : AppColors.roseError.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isAnyConnected
                              ? AppColors.emeraldAccent.withValues(alpha: 0.4)
                              : AppColors.roseError.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        statusLabel,
                        style: AppTypography.labelSmall.copyWith(
                          color: isAnyConnected
                              ? AppColors.emeraldAccent
                              : AppColors.roseError,
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Live Load-Cell Reading Card
                GlassmorphicCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'LIVE LOAD-CELL READING',
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.metricCaption.copyWith(
                                color: AppColors.textCyanHighlight,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              bottleState.formattedLastReadingTime,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.labelSmall.copyWith(
                                color: isLiveConnected
                                    ? AppColors.emeraldAccent
                                    : AppColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${bottleState.currentVolumeMl}',
                            style: AppTypography.displaySmall.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'ml / g',
                            style: AppTypography.titleSmall.copyWith(
                              color: AppColors.azureAccent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${bottleState.fillPercentage}% full • ${bottleState.packetCount} pkts',
                              textAlign: TextAlign.right,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Device Specs Card
                GlassmorphicCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildSpecItem(
                        (isLiveConnected
                                ? bottleState.isBatteryCharging
                                : service.isBatteryCharging)
                            ? Icons.battery_charging_full_rounded
                            : ((isLiveConnected
                                        ? bottleState.batteryPercent
                                        : service.batteryPercent) >=
                                    50
                                ? Icons.battery_full_rounded
                                : Icons.battery_3_bar_rounded),
                        '${isLiveConnected ? bottleState.batteryPercent : service.batteryPercent}%',
                        (isLiveConnected
                                ? bottleState.isBatteryCharging
                                : service.isBatteryCharging)
                            ? 'Charging'
                            : 'Battery',
                        (isLiveConnected
                                ? bottleState.isBatteryCharging
                                : service.isBatteryCharging)
                            ? AppColors.cyanAccent
                            : AppColors.emeraldAccent,
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: AppColors.glassBorder,
                      ),
                      _buildSpecItem(
                        Icons.memory_rounded,
                        service.firmwareVersion,
                        'Firmware',
                        AppColors.cyanAccent,
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: AppColors.glassBorder,
                      ),
                      _buildSpecItem(
                        Icons.local_drink_rounded,
                        '${bottleState.totalCapacityMl}ml',
                        'Capacity',
                        AppColors.azureAccent,
                      ),
                    ],
                  ),
                ),

                if (notifier.canSendCommands) ...[
                  const SizedBox(height: 16),
                  Text(
                    'LOAD-CELL CALIBRATION & TARE',
                    style: AppTypography.metricCaption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _runScaleCommand(
                          context,
                          notifier.tareScale,
                          'Tare command sent (scale zeroed).',
                        ),
                        icon: const Icon(Icons.exposure_zero_rounded, size: 17),
                        label: const Text('Tare Zero'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _runScaleCommand(
                          context,
                          notifier.setEmptyBottle,
                          'Empty bottle weight saved.',
                        ),
                        icon: const Icon(Icons.water_drop_outlined, size: 17),
                        label: const Text('Set Empty'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showCalibrateDialog(context, notifier),
                        icon: const Icon(Icons.scale_rounded, size: 17),
                        label: const Text('Calibrate'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [500, 750, 1000, 1500].map((cap) {
                      final selected = bottleState.totalCapacityMl == cap;
                      return ChoiceChip(
                        label: Text('$cap ml'),
                        selected: selected,
                        onSelected: (_) => _runScaleCommand(
                          context,
                          () => notifier.setBottleCapacityMl(cap),
                          'Bottle capacity set to $cap ml.',
                        ),
                      );
                    }).toList(),
                  ),
                ],

                const SizedBox(height: 18),

                // UV-C Sterilization Action Card
                GlassmorphicCard(
                  padding: const EdgeInsets.all(18),
                  borderColor:
                      service.isSterilizing ? const Color(0xFFA855F7) : null,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: service.isSterilizing
                              ? const Color(0xFFA855F7).withValues(alpha: 0.2)
                              : AppColors.surface,
                        ),
                        child: Icon(
                          Icons.cleaning_services_rounded,
                          color: service.isSterilizing
                              ? const Color(0xFFA855F7)
                              : AppColors.skyHighlight,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              service.isSterilizing
                                  ? 'UV-C Cleanse Running...'
                                  : 'UV-C Self-Sterilization',
                              style: AppTypography.titleSmall.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              service.isSterilizing
                                  ? '${service.sterilizationSecondsRemaining}s remaining • Purifying water'
                                  : '99.9% germicidal purification cycle',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: service.isSterilizing
                            ? null
                            : () => service.startUvcSterilization(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: service.isSterilizing
                              ? const Color(0xFFA855F7)
                              : AppColors.cyanAccent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        child: Text(
                          service.isSterilizing ? 'Active' : 'Clean',
                          style: AppTypography.labelSmall.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // LED Glow Reminder Interval
                Text(
                  'LED GLOW REMINDER CADENCE',
                  style: AppTypography.metricCaption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [30, 45, 60, 90].map((interval) {
                    final isSelected =
                        service.reminderIntervalMinutes == interval;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => service.setReminderInterval(interval),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.cyanAccent.withValues(alpha: 0.18)
                                  : AppColors.surface.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.cyanAccent
                                    : AppColors.glassBorder,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                '${interval}m',
                                style: AppTypography.labelSmall.copyWith(
                                  color: isSelected
                                      ? AppColors.cyanAccent
                                      : AppColors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          if (isLiveConnected) {
                            await notifier.disconnectDevice();
                          }
                          if (context.mounted) {
                            Navigator.pop(context);
                            context.go('/ble-scan');
                          }
                        },
                        icon: const Icon(Icons.bluetooth_searching_rounded, size: 18),
                        label: Text(isLiveConnected ? 'Disconnect' : 'Pair ESP32'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          foregroundColor: AppColors.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: AppColors.glassBorder),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSpecItem(
    IconData icon,
    String value,
    String label,
    Color accentColor,
  ) {
    return Column(
      children: [
        Icon(icon, size: 20, color: accentColor),
        const SizedBox(height: 6),
        Text(
          value,
          style: AppTypography.titleSmall.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          label,
          style: AppTypography.labelSmall.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

